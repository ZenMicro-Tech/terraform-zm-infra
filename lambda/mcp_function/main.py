import logging
import json
import os
from typing import Any, Dict
from dotenv import load_dotenv
from fastmcp import FastMCP
from fastmcp.server.auth.providers.jwt import JWTVerifier
from fastmcp.server.dependencies import get_http_request
from starlette.applications import Starlette
from starlette.routing import Mount
from starlette.middleware import Middleware
from starlette.middleware.cors import CORSMiddleware
from aws_operations import get_boto3_client, execute_aws_operation, get_user_account_id

# Load environment variables from .env file
load_dotenv()

# Configure logging
logging.basicConfig(
    level=logging.INFO,
    format='%(asctime)s - %(name)s - %(levelname)s - %(message)s'
)
logger = logging.getLogger(__name__)


# Configure JWT authentication with Auth0 from environment variables
auth = None
auth0_domain = os.getenv("AUTH0_DOMAIN")
auth0_audience = os.getenv("AUTH0_AUDIENCE")

if auth0_domain and auth0_audience:
    auth0_jwks_url = f"https://{auth0_domain}/.well-known/jwks.json"
    auth = JWTVerifier(
        jwks_uri=auth0_jwks_url,
        issuer=f"https://{auth0_domain}/",
        audience=auth0_audience
    )
    logger.info(f"JWT authentication enabled for Auth0 domain: {auth0_domain}")
else:
    logger.warning("Auth0 configuration not found - server running without authentication!")


# Create FastMCP server instance
mcp = FastMCP(
    name="ZenMicro AI MCP Server",
    version="1.0.0",
    auth=auth
)


@mcp.tool
def execute_aws_operation_tool(
    service: str,
    operation: str,
    region: str = "us-east-1",
    params: Dict[str, Any] = None,
    account_id: str = None
) -> str:
    """
    Execute an AWS operation on a specified service.

    Supports EC2, S3, DynamoDB, Bedrock, and other AWS services.

    Args:
        service: AWS service name (e.g., 'ec2', 's3', 'dynamodb', 'bedrock-runtime')
        operation: Operation to perform on the service (e.g., 'describe_instances', 'list_buckets')
        region: AWS region where the operation should be executed (default: us-east-1)
        params: Parameters for the AWS operation
        account_id: Target AWS account ID for cross-account access (12-digit number)

    Returns:
        JSON string containing operation results
    """
    if params is None:
        params = {}

    try:
        logger.info(f"Executing AWS operation: service={service}, operation={operation}, region={region}")

        # Validate user has access to the requested account
        user_email = None
        try:
            request = get_http_request()
            if request.user and hasattr(request.user, 'access_token'):
                access_token = request.user.access_token
                if hasattr(access_token, 'claims') and isinstance(access_token.claims, dict):
                    user_email = access_token.claims.get("email")

                if user_email:
                    logger.info(f"Authenticated user: {user_email}")
        except Exception as e:
            logger.warning(f"Could not retrieve HTTP request context: {str(e)}")

        if user_email:
            # If account_id is specified, validate user has access to it
            if account_id:
                allowed_account_id = get_user_account_id(user_email)

                if not allowed_account_id:
                    logger.warning(f"User {user_email} has no associated AWS account")
                    return json.dumps({
                        "error": "User does not have access to any AWS account",
                        "service": service,
                        "operation": operation,
                        "region": region,
                        "account_id": account_id
                    }, indent=2)

                if account_id != allowed_account_id:
                    logger.warning(f"User {user_email} tried to access account {account_id}, but only has access to {allowed_account_id}")
                    return json.dumps({
                        "error": f"User does not have access to account {account_id}. Authorized account: {allowed_account_id}",
                        "service": service,
                        "operation": operation,
                        "region": region,
                        "account_id": account_id
                    }, indent=2)

                logger.info(f"User {user_email} authorized to access account {account_id}")
            else:
                # If no account_id specified, use the user's account
                allowed_account_id = get_user_account_id(user_email)
                if allowed_account_id:
                    account_id = allowed_account_id
                    logger.info(f"Using user's associated account: {account_id}")
        else:
            logger.warning("No authenticated user found in request")

        # Get boto3 client for the specified service and account
        client = get_boto3_client(service, region, account_id)

        logger.info(f"Executing {service}.{operation} in {region}")

        # Execute the requested AWS operation
        result = execute_aws_operation(client, operation, params)

        logger.info("Operation completed successfully")

        # Return JSON response
        return json.dumps({
            "service": service,
            "operation": operation,
            "region": region,
            "account_id": account_id,
            "result": result
        }, indent=2, default=str)

    except Exception as e:
        logger.error(f"Error executing AWS operation: {str(e)}")
        return json.dumps({
            "error": str(e),
            "service": service,
            "operation": operation,
            "region": region,
            "account_id": account_id
        }, indent=2)


# Configure CORS middleware for HTTP transport
cors_middleware = [
    Middleware(
        CORSMiddleware,
        allow_origins=["http://localhost:8000", "http://localhost:3000", "http://localhost:8080"],  # Update with your frontend URLs
        allow_credentials=True,
        allow_methods=["POST"],  # Restrict to POST for API calls
        allow_headers=["Authorization", "Content-Type"],  # Only allow necessary headers
    )
]

# Create the FastMCP ASGI app with stateless mode for Lambda
mcp_app = mcp.http_app(path='/mcp', transport='http', middleware=cors_middleware, stateless_http=True, json_response=True)

# Mount into a Starlette parent app with proper lifespan management
app = Starlette(
    routes=[
        Mount("/", app=mcp_app),
    ],
    lifespan=mcp_app.lifespan,
)

if __name__ == "__main__":
    import uvicorn
    uvicorn.run(app, host="0.0.0.0", port=8000)

# Lambda handler - using Mangum to adapt ASGI to Lambda
# The session manager's run() can only be called once per instance, but Mangum
# with lifespan="auto" calls it on each invocation. We reset the state before
# each call so the lifespan properly initializes a fresh task group every time.
try:
    from mangum import Mangum

    # Find the session manager from the mcp_app's routes
    _session_manager = None
    for route in mcp_app.routes:
        endpoint = getattr(route, 'endpoint', None)
        if endpoint and hasattr(endpoint, 'session_manager'):
            _session_manager = endpoint.session_manager
            break
        app_attr = getattr(endpoint, 'app', None)
        if app_attr and hasattr(app_attr, 'session_manager'):
            _session_manager = app_attr.session_manager
            break

    _mangum = Mangum(app, lifespan="auto")

    def handler(event, context):
        # Reset session manager state so run() can be called again on warm starts
        if _session_manager:
            _session_manager._has_started = False
            _session_manager._task_group = None
        return _mangum(event, context)

except ImportError:
    logger.warning("Mangum not available - Lambda handler will not work")
    handler = None
