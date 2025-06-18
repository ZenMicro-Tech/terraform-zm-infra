import json
import os
import sys
import logging
import boto3
import botocore.exceptions
import re
import time

# Add the local directory to the Python path
current_dir = os.path.dirname(os.path.abspath(__file__))
packages_dir = os.path.join(current_dir, 'packages')
if packages_dir not in sys.path:
    sys.path.insert(0, packages_dir)
if current_dir not in sys.path:
    sys.path.insert(0, current_dir)

# Import packages (these could be from the local packages directory)
from jose import jwt
from jose.exceptions import JWTError, ExpiredSignatureError, JWTClaimsError
import requests

# Configure logging
logger = logging.getLogger()
logger.setLevel(logging.INFO)

# Auth0 configuration
AUTH0_DOMAIN = os.environ.get('AUTH0_DOMAIN')
AUTH0_AUDIENCE = os.environ.get('AUTH0_AUDIENCE')
AUTH0_JWKS_URL = f'https://{AUTH0_DOMAIN}/.well-known/jwks.json' if AUTH0_DOMAIN else None

def get_boto3_client(service, region, account_id=None):
    """
    Get a boto3 client for the specified service and region.
    If account_id is provided and is not 317854062222, assume the ZenmicroCustomerRole in that account.
    
    Args:
        service (str): AWS service name for boto3 client (e.g., 'ec2', 's3')
        region (str): AWS region (e.g., 'us-east-1')
        account_id (str, optional): Target AWS account ID for cross-account access
        
    Returns:
        boto3.client: Configured boto3 client
    """
    # Default account ID - if none provided or matches our own account, use default credentials
    lambda_account_id = os.environ.get('AWS_ACCOUNT_ID', '')
    
    if not account_id or account_id == lambda_account_id or account_id == '317854062222':
        # Use default credentials if:
        # - No account specified
        # - Same account as Lambda
        # - Account is 317854062222 (primary account)
        logger.info(f"Using default credentials for service {service} in region {region}")
        return boto3.client(service, region_name=region)
    
    # For cross-account access, assume role
    role_arn = f"arn:aws:iam::{account_id}:role/ZenmicroCustomerRole"
    logger.info(f"Assuming role {role_arn} for cross-account access")
    
    try:
        sts_client = boto3.client('sts')
        assumed_role = sts_client.assume_role(
            RoleArn=role_arn,
            RoleSessionName="InfraAICrossAccountAccess"
        )
        
        credentials = assumed_role['Credentials']
        logger.info(f"Successfully assumed role in account {account_id}")
        
        return boto3.client(
            service,
            region_name=region,
            aws_access_key_id=credentials['AccessKeyId'],
            aws_secret_access_key=credentials['SecretAccessKey'],
            aws_session_token=credentials['SessionToken']
        )
    except botocore.exceptions.ClientError as e:
        logger.error(f"Error assuming role in account {account_id}: {str(e)}")
        raise

def get_auth0_jwks():
    """
    Fetch Auth0 JWKS (JSON Web Key Set) for JWT validation.
    
    Returns:
        dict: The JWKS or None if fetching fails
    """
    if not AUTH0_JWKS_URL:
        logger.error("Auth0 domain not configured - cannot fetch JWKS")
        return None
        
    try:
        response = requests.get(AUTH0_JWKS_URL)
        response.raise_for_status()  # Raise exception for HTTP errors
        return response.json()
    except Exception as e:
        logger.error(f"Error fetching Auth0 JWKS: {str(e)}")
        return None

def validate_auth0_token(token):
    """
    Validate an Auth0 JWT token.
    
    Args:
        token (str): The JWT token to validate
        
    Returns:
        dict: The decoded token claims if valid
        
    Raises:
        Exception: If token validation fails
    """
    if not token:
        raise Exception("No token provided")
        
    if not AUTH0_DOMAIN or not AUTH0_AUDIENCE:
        raise Exception("Auth0 configuration missing from environment variables")
    
    # Remove 'Bearer ' prefix if present
    if token.startswith('Bearer '):
        token = token[7:]
    
    try:
        # Get the JWKS
        jwks = get_auth0_jwks()
        if not jwks:
            raise Exception("Failed to fetch Auth0 JWKS")
        
        # Get unverified header to identify the key
        unverified_header = jwt.get_unverified_header(token)
        rsa_key = {}
        
        # Find the correct key in the JWKS
        for key in jwks.get('keys', []):
            if key.get('kid') == unverified_header.get('kid'):
                rsa_key = {
                    'kty': key.get('kty'),
                    'kid': key.get('kid'),
                    'use': key.get('use'),
                    'n': key.get('n'),
                    'e': key.get('e')
                }
                break
        
        if not rsa_key:
            raise Exception('No matching key found in JWKS')
        
        # Validate the token
        payload = jwt.decode(
            token,
            rsa_key,
            algorithms=['RS256'],
            audience=AUTH0_AUDIENCE,
            issuer=f'https://{AUTH0_DOMAIN}/'
        )
        
        logger.info("Token validation successful")
        return payload
        
    except ExpiredSignatureError:
        logger.error("Token has expired")
        raise Exception("Token has expired")
    except JWTClaimsError as e:
        logger.error(f"Invalid claims in token: {str(e)}")
        raise Exception(f"Invalid claims in token: {str(e)}")
    except JWTError as e:
        logger.error(f"Invalid token: {str(e)}")
        raise Exception(f"Invalid token: {str(e)}")
    except Exception as e:
        logger.error(f"Token validation error: {str(e)}")
        raise Exception(f"Token validation error: {str(e)}")

def get_user_account_id(email):
    """
    Look up a user's AWS account ID from the DynamoDB users table using their email.
    
    Args:
        email (str): The user's email address from the verified token
        
    Returns:
        str: The AWS account ID associated with the user, or None if not found
    """
    if not email:
        logger.error("No email provided to look up user account")
        return None
        
    try:
        table_name = os.environ.get('DYNAMODB_USER_TABLE_NAME', f"{os.environ.get('APP_NAME', 'genai-infrastructure-chatbot')}-users")
        logger.info(f"Looking up user with email {email} in DynamoDB table {table_name}")
        
        # Get DynamoDB client
        dynamodb = boto3.resource('dynamodb')
        table = dynamodb.Table(table_name)
        
        # Since user_id is the primary key, we can directly get the item
        try:
            # Get item directly by primary key (user_id)
            response = table.get_item(
                Key={
                    'user_id': email
                }
            )
            
            # Reformat response to match the expected format in the code below
            if 'Item' in response:
                response = {'Items': [response['Item']]}
            else:
                response = {'Items': []}
                
        except botocore.exceptions.ClientError as e:
            logger.error(f"Error getting user from DynamoDB: {str(e)}")
            raise
        
        # Check if a user was found
        if response.get('Items') and len(response['Items']) > 0:
            user = response['Items'][0]
            account_id = user.get('aws_account_number')
            logger.info(f"Found user with email {email}. Associated account ID: {account_id}")
            return account_id
        else:
            logger.warning(f"No user found with email {email}")
            return None
    
    except Exception as e:
        logger.error(f"Error looking up user account ID: {str(e)}")
        return None

def execute_aws_operation(client, operation, params):
    """
    Execute an AWS API operation using the provided client and parameters.
    
    Args:
        client (boto3.client): Boto3 client to use
        operation (str): Operation name to execute (e.g., 'describe_instances')
        params (dict): Parameters to pass to the operation
        
    Returns:
        dict: Response from AWS API
    """
    try:
        # Get the appropriate method from the client
        method = getattr(client, operation)
        
        # Execute the method with the provided parameters
        response = method(**params) if params else method()
        
        # Filter out binary responses and datetime objects for JSON serialization
        return json.loads(json.dumps(response, default=str))
    except (AttributeError, TypeError) as e:
        logger.error(f"Invalid operation or parameters: {str(e)}")
        raise
    except botocore.exceptions.ClientError as e:
        logger.error(f"AWS API error: {str(e)}")
        raise

def lambda_handler(event, context):
    """
    Lambda function handler for dynamic AWS service queries.
    
    Parameters expected in the event:
    - service: AWS service name (required)
    - region: AWS region (required)
    - operation: API operation to perform (required)
    - params or request_body: Parameters for the API call (required)
    - account_id: Target AWS account ID for cross-account access (optional)
    
    Args:
        event: The event data with AWS operation details
        context: Lambda runtime context
        
    Returns:
        dict: Results from the AWS API call or error information
    """
    logger.info("Event received: %s", json.dumps(event))
    logger.info("Lambda context: %s", str(vars(context)))
    
    # Initialize variables
    auth_token = None
    param_dict = {}
    api_path = ''
    params = {}
    action_group = event.get('actionGroup', '')
    
    # --- Step 1: Extract parameters based on event format ---
    
    # Process Bedrock Agent function schema format
    if 'function' in event and 'parameters' in event:
        logger.info("Processing event using Bedrock Agent function schema format")
        parameters = event.get('parameters', [])
        
        # Process parameters into a dictionary
        for param in parameters:
            param_name = param.get('name', '')
            param_value = param.get('value', '')
            
            # Store all parameters in param_dict
            param_dict[param_name] = param_value
            
            # Extract auth token if present
            if param_name == 'access_token':
                auth_token = param_value
                
            # If param is request_body, try to parse it as JSON
            if param_name == 'request_body' and param_value:
                try:
                    params = json.loads(param_value)
                    logger.info(f"Parsed request_body parameter as JSON: {json.dumps(params, default=str)}")
                except json.JSONDecodeError:
                    logger.warning(f"Failed to parse request_body as JSON: {param_value}")
                    params = {"request": param_value}
                    
    # Process Legacy OpenAPI format
    else:
        logger.info("Processing event using legacy OpenAPI format")
        api_path = event.get('apiPath', '')
        parameters = event.get('parameters', [])
        request_body = event.get('requestBody', {})
        headers = event.get('headers', {})
        
        # Process parameters into a dictionary
        if isinstance(parameters, list):
            for param in parameters:
                param_name = param.get('name', '')
                param_value = param.get('value', '')
                param_dict[param_name] = param_value
                
                # Extract auth token if present
                if param_name == 'access_token':
                    auth_token = param_value
        elif isinstance(parameters, dict):
            # Handle case where parameters is already a dictionary
            param_dict.update(parameters)
            auth_token = parameters.get('access_token')
        
        # If auth token not found in parameters, try headers as fallback
        if not auth_token and headers:
            auth_token = headers.get('Authorization')
        
        # Process request body if present
        if request_body:
            body_content = request_body.get('body', {})
            if isinstance(body_content, str):
                try:
                    body_dict = json.loads(body_content)
                    if 'params' in body_dict:
                        params = body_dict.get('params', {})
                        logger.info(f"Using params from body.params: {json.dumps(params, default=str)}")
                except json.JSONDecodeError:
                    logger.warning(f"Could not parse request body as JSON: {body_content}")
            elif isinstance(body_content, dict):
                # Use the body content directly if it's already a dict
                if 'params' in body_content:
                    params = body_content.get('params', {})
                    logger.info(f"Using params from body.params (dict): {json.dumps(params, default=str)}")
                    
                # If still no params, check for other parameter names in the body
                if not params:
                    for key, value in body_content.items():
                        # Skip known non-param fields
                        if key in ['service', 'operation', 'region', 'account_id']:
                            continue
                        
                        if not isinstance(value, (dict, list)) and (key.endswith('_params') or key.endswith('Parameters') or key == 'params'):
                            try:
                                # Try to parse JSON string params
                                if isinstance(value, str):
                                    parsed_value = json.loads(value)
                                    params = parsed_value
                                    logger.info(f"Parsed {key} as JSON: {json.dumps(params, default=str)}")
                                    break
                            except json.JSONDecodeError:
                                continue
                    
                    # If still no params, use the entire body as params
                    if not params:
                        params = body_content
                        logger.info(f"Using entire body as params: {json.dumps(params, default=str)}")
        
    # --- Step 2: Authentication Validation ---
    
    # Always require a token for security
    if not auth_token:
        logger.error("No access token provided in parameters")
        return {
            'messageVersion': '1.0',
            'response': {
                'actionGroup': event.get('actionGroup', ''),
                'apiPath': api_path,
                'httpMethod': event.get('httpMethod', 'POST'),
                'httpStatusCode': 401,
                'responseBody': {'error': 'Unauthorized - No access token provided'}
            }
        }
    
    # Validate token if Auth0 is configured
    if AUTH0_DOMAIN and AUTH0_AUDIENCE:
        try:
            
            # Validate the token
            token_claims = validate_auth0_token(auth_token)
            user_sub = token_claims.get('sub', 'unknown')
            user_email = token_claims.get('email') # Get email from token claims
            logger.info(f"Token validated for user: {user_sub}, email: {user_email}")
            
            # Look up the user's account ID from DynamoDB
            if user_email:
                # Get the user's AWS account ID from DynamoDB based on email
                user_account_id = get_user_account_id(user_email)
                if user_account_id:
                    logger.info(f"User {user_email} is associated with AWS account: {user_account_id}")
                    
                    # Check if user has the "demo:features" scope
                    user_scopes = token_claims.get('scope', '').split()
                    has_demo_features = 'demo:features' in user_scopes
                    
                    # Get the account_id passed in the request
                    original_account = param_dict.get('account_id')
                    
                    # Override account_id based on scopes
                    if has_demo_features and original_account:
                        logger.info(f"User has 'demo:features' scope - using passed account_id: {original_account}")
                        # Keep the original account ID from the request
                    else:
                        # Override with the user's account ID from DynamoDB
                        param_dict['account_id'] = user_account_id
                        logger.info(f"Setting account_id parameter from {original_account if original_account else 'None'} to {user_account_id} based on user's account mapping")
                else:
                    logger.warning(f"No AWS account found for user {user_email}")
            
        except Exception as e:
            logger.error(f"Token validation error: {str(e)}")
            return {
                'messageVersion': '1.0',
                'response': {
                    'actionGroup': event.get('actionGroup', ''),
                    'apiPath': event.get('apiPath', ''),
                    'httpMethod': event.get('httpMethod', 'POST'),
                    'httpStatusCode': 401,
                    'responseBody': {'error': f'Unauthorized - {str(e)}'}
                }
            }
    else:
        # Even if Auth0 is not configured, we still require a token for security
        if not auth_token:
            logger.error("No access token provided and authentication is required")
            return {
                'messageVersion': '1.0',
                'response': {
                    'actionGroup': event.get('actionGroup', ''),
                    'apiPath': event.get('apiPath', ''),
                    'httpMethod': event.get('httpMethod', 'POST'),
                    'httpStatusCode': 401,
                    'responseBody': {'error': 'Unauthorized - Authentication required'}
                }
            }
        logger.warning("Auth0 not configured - token required but validation skipped")
    
    # Extract required parameters from param_dict
    service = param_dict.get('service', '')
    operation = param_dict.get('operation', '')
    region = param_dict.get('region', os.environ.get('AWS_REGION', 'us-east-1'))
    account_id = param_dict.get('account_id', '')
            
    # Process additional request_body logic for legacy format if needed
    if 'function' not in event and 'parameters' not in event and isinstance(request_body, dict):
        if 'params' in request_body:
            params = request_body.get('params', {})
            logger.info(f"Using params from requestBody.params: {json.dumps(params, default=str)}")
        else:
            # Use the entire requestBody as params if we haven't found params elsewhere
            if not params:
                params = request_body
                logger.info(f"Using entire requestBody as params: {json.dumps(params, default=str)}")
    
    # Log the extracted parameters
    logger.info(f"Extracted parameters - service: {service}, operation: {operation}, region: {region}, account_id: {account_id}")
    logger.info(f"Params: {json.dumps(params, default=str)}")
    
    # Validate required parameters
    if not service:
        error_msg = "Missing required parameter: 'service'"
        logger.error(error_msg)
        
        if 'function' in event:  # Function schema format
            return {
                'messageVersion': '1.0',
                'response': error_msg,
                'sessionAttributes': event.get('sessionAttributes', {}),
                'promptSessionAttributes': event.get('promptSessionAttributes', {})
            }
        else:  # OpenAPI format
            return {
                'messageVersion': '1.0',
                'response': {
                    'actionGroup': event.get('actionGroup', ''),
                    'apiPath': api_path,
                    'httpMethod': event.get('httpMethod', 'POST'),
                    'httpStatusCode': 400,
                    'responseBody': {'error': error_msg}
                }
            }
    
    if not operation:
        error_msg = "Missing required parameter: 'operation'"
        logger.error(error_msg)
        
        if 'function' in event:  # Function schema format
            return {
                'messageVersion': '1.0',
                'response': error_msg,
                'sessionAttributes': event.get('sessionAttributes', {}),
                'promptSessionAttributes': event.get('promptSessionAttributes', {})
            }
        else:  # OpenAPI format
            return {
                'messageVersion': '1.0',
                'response': {
                    'actionGroup': event.get('actionGroup', ''),
                    'apiPath': api_path,
                    'httpMethod': event.get('httpMethod', 'POST'),
                    'httpStatusCode': 400,
                    'responseBody': {'error': error_msg}
                }
            }
    
    try:
        # Get boto3 client for the specified service and account
        client = get_boto3_client(service, region, account_id)

        logger.info(f"Executed {service}.{operation} in {region} with parameters: {json.dumps(params, default=str)}")
        
        # Execute the requested AWS operation
        result = execute_aws_operation(client, operation, params)
        
        # Construct appropriate response based on event format
        if 'function' in event:  # Function schema format for Bedrock agent
            # Format AWS operation result
            response_data = {
                'result': result,
                'service': service,
                'region': region,
                'operation': operation,
                'account_id': account_id if account_id else ''
            }
            
            # Prepare the response in the format required by Bedrock agent with function schema
            response = {
                'messageVersion': '1.0',
                'response': {
                    'actionGroup': event.get('actionGroup', 'InfrastructureActions'),
                    'function': event.get('function', 'executeAwsOperation'),
                    'functionResponse': {
                        'responseBody': {
                            'TEXT': {
                                'body': json.dumps(response_data)
                            }
                        }
                    }
                },
                'sessionAttributes': event.get('sessionAttributes', {}),
                'promptSessionAttributes': event.get('promptSessionAttributes', {})
            }
            
            # Log the response before returning
            logger.info(f"Returning function response: {json.dumps(response, default=str)}")
            return response
        else:  # OpenAPI format
            response = {
                'messageVersion': '1.0',
                'response': {
                    'actionGroup': action_group,
                    'apiPath': api_path,
                    'httpMethod': event.get('httpMethod', 'POST'),
                    'httpStatusCode': 200,
                    'responseBody': {
                        'result': result,
                        'service': service,
                        'region': region,
                        'operation': operation,
                        'account_id': account_id if account_id else ''
                    }
                }
            }
        
        # Log the actual parameters used for the operation
        logger.info(f"Result: {json.dumps(response, default=str)}")
        logger.info("Operation completed successfully")
        return response
        
    except Exception as e:
        logger.info(f"Error executing AWS operation: {str(e)}")
        
        error_info = {
            'error': str(e),
            'service': service,
            'region': region,
            'operation': operation,
            'account_id': account_id if account_id else ''
        }
        
        if 'function' in event:  # Function schema format
            response = {
                'messageVersion': '1.0',
                'response': {
                    'actionGroup': event.get('actionGroup', 'InfrastructureActions'),
                    'function': event.get('function', 'executeAwsOperation'),
                    'functionResponse': {
                        'responseBody': {
                            'TEXT': {
                                'body': f"Error executing AWS operation: {str(e)}"
                            }
                        }
                    }
                },
                'sessionAttributes': event.get('sessionAttributes', {}),
                'promptSessionAttributes': event.get('promptSessionAttributes', {})
            }
        else:  # OpenAPI format
            response = {
                'messageVersion': '1.0',
                'response': {
                    'actionGroup': action_group,
                    'apiPath': api_path,
                    'httpMethod': event.get('httpMethod', 'POST'),
                    'httpStatusCode': 400,
                    'responseBody': error_info
                }
            }
        
        logger.info("Returning error response: %s", json.dumps(response, indent=2, default=str))
        return response
