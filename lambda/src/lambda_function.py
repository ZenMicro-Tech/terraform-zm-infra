import json
import os
import logging
import boto3
import botocore.exceptions
import re

# Configure logging
logger = logging.getLogger()
logger.setLevel(logging.INFO)

def get_boto3_client(service, region, account_id=None):
    """
    Get a boto3 client for the specified service and region.
    If account_id is provided, assume role in that account.
    
    Args:
        service (str): AWS service name for boto3 client (e.g., 'ec2', 's3')
        region (str): AWS region (e.g., 'us-east-1')
        account_id (str, optional): Target AWS account ID for cross-account access
        
    Returns:
        boto3.client: Configured boto3 client
    """
    if not account_id or account_id == os.environ.get('AWS_ACCOUNT_ID', ''):
        # Use default credentials if no account specified or same account
        return boto3.client(service, region_name=region)
    
    # For cross-account access, assume role
    #role_arn = f"arn:aws:iam::{account_id}:role/{os.environ.get('CROSS_ACCOUNT_ROLE_NAME', 'CrossAccountAccessRole')}"
    
    try:
        sts_client = boto3.client('sts')
        # assumed_role = sts_client.assume_role(
        #     RoleArn=role_arn,
        #     RoleSessionName="LambdaCrossAccountAccess"
        # )
        
        #credentials = assumed_role['Credentials']
        return boto3.client(
            service,
            region_name=region,
            # aws_access_key_id=credentials['AccessKeyId'],
            # aws_secret_access_key=credentials['SecretAccessKey'],
            # aws_session_token=credentials['SessionToken']
        )
    except botocore.exceptions.ClientError as e:
        logger.error(f"Error assuming role in account {account_id}: {str(e)}")
        raise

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
    - params: Parameters for the API call (optional)
    - account_id: Target AWS account ID for cross-account access (optional)
    
    Args:
        event: The event data with AWS operation details
        context: Lambda runtime context
        
    Returns:
        dict: Results from the AWS API call or error information
    """
    logger.info("Event received: %s", json.dumps(event))
    logger.info("Lambda context: %s", str(vars(context)))
    
    # Extract request details
    api_path = event.get('apiPath', '')
    parameters = event.get('parameters', [])
    request_body = event.get('requestBody', {})
    
    # Process parameters into a dictionary for easier access
    param_dict = {}
    for param in parameters:
        param_dict[param.get('name', '')] = param.get('value', '')
    
    # Get required parameters
    service = param_dict.get('service')

    if service == "costexplorer":
        service = "ce"
        
    region = param_dict.get('region', 'us-east-1')
    operation = param_dict.get('operation')
    account_id = param_dict.get('account_id', '317854062222')
    
    # Get params from request body according to the actual format sent by Bedrock agent
    params = {}
    
    # Log the full request body structure for debugging
    logger.info(f"Request body structure: {json.dumps(request_body, default=str)}")
    
    # Check if request body exists and has the expected Bedrock agent structure
    if request_body and isinstance(request_body, dict):
        # Case 1: Bedrock agent sends a nested structure with content->application/json->properties
        if 'content' in request_body and 'application/json' in request_body['content']:
            properties = request_body['content']['application/json'].get('properties', [])
            
            # Find the params property in the properties array
            for prop in properties:
                if prop.get('name') == 'params' and 'value' in prop:
                    param_value = prop['value']
                    # If the value is a string, parse it as JSON
                    if isinstance(param_value, str):
                        try:
                            params = json.loads(param_value)
                            logger.info(f"Successfully parsed params from Bedrock agent format: {json.dumps(params, default=str)}")
                        except json.JSONDecodeError:
                            logger.warning(f"Failed to parse params value as JSON: {param_value}")
                    # If it's already an object, use it directly
                    elif isinstance(param_value, dict):
                        params = param_value
        # Case 2: Direct params object in request body (our original expected format)
        elif 'params' in request_body:
            params = request_body.get('params', {})
    
    # Fall back to 'params' in query parameters if not in body
    if not params and 'params' in param_dict:
        try:
            params = json.loads(param_dict['params'])
            logger.info(f"Using params from query parameters: {json.dumps(params, default=str)}")
        except (json.JSONDecodeError, TypeError):
            logger.warning(f"Failed to parse params from query parameter: {param_dict.get('params')}")
            params = {}
    
    # Log the final params that will be used
    logger.info(f"Final params to be used: {json.dumps(params, default=str)}")
    
    # Validate required parameters
    if not service:
        error_msg = "Missing required parameter: 'service'"
        logger.error(error_msg)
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
        
        # Return successful response
        response = {
            'messageVersion': '1.0',
            'response': {
                'actionGroup': event.get('actionGroup', ''),
                'apiPath': api_path,
                'httpMethod': event.get('httpMethod', 'POST'),
                'httpStatusCode': 200,
                'responseBody': {
                    'result': result,
                    'service': service,
                    'region': region,
                    'operation': operation,
                    'account_id': account_id
                }
            }
        }
        
        # Log the actual parameters used for the operation
        
        logger.info(f"Result: {json.dumps(response, default=str)}")
        logger.info("Operation completed successfully")
        return response
        
    except Exception as e:
        logger.info(f"Error executing AWS operation: {str(e)}")
        
        response = {
            'messageVersion': '1.0',
            'response': {
                'actionGroup': event.get('actionGroup', ''),
                'apiPath': api_path,
                'httpMethod': event.get('httpMethod', 'POST'),
                'httpStatusCode': 400,
                'responseBody': {
                    'error': str(e),
                    'service': service,
                    'region': region,
                    'operation': operation,
                    'account_id': account_id
                }
            }
        }
        
        logger.info("Returning error response: %s", json.dumps(response, indent=2, default=str))
        return response
