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
    api_path = ''
    param_dict = {}
    params = {}
    action_group = event.get('actionGroup', '')
    
    # Handle different event structures based on source
    if 'function' in event and 'parameters' in event:  # New Bedrock Agent function schema format
        logger.info("Processing event using Bedrock Agent function schema format")
        parameters = event.get('parameters', [])
        
        # Process parameters into a dictionary
        for param in parameters:
            param_name = param.get('name', '')
            param_value = param.get('value', '')
            param_dict[param_name] = param_value
            
            # If param is request_body, try to parse it as JSON
            if param_name == 'request_body' and param_value:
                try:
                    params = json.loads(param_value)
                    logger.info(f"Parsed request_body parameter as JSON: {json.dumps(params, default=str)}")
                except json.JSONDecodeError:
                    logger.warning(f"Failed to parse request_body as JSON: {param_value}")
                    # Use it as string if can't parse
                    params = {"request": param_value}
    else:  # Legacy OpenAPI format
        logger.info("Processing event using legacy OpenAPI format")
        api_path = event.get('apiPath', '')
        parameters = event.get('parameters', [])
        request_body = event.get('requestBody', {})
        
        # Process parameters into a dictionary
        for param in parameters:
            param_dict[param.get('name', '')] = param.get('value', '')
        
        # Try to extract params from different possible locations in the event
        if request_body:
            # Case 1: Legacy format - the param is one of the top-level keys in the body
            if 'body' in request_body:
                body_content = request_body.get('body', {})
                if isinstance(body_content, str):
                    try:
                        body_dict = json.loads(body_content)
                        if 'params' in body_dict:
                            params = body_dict.get('params', {})
                            logger.info(f"Using params from body.params: {json.dumps(params, default=str)}")
                    except json.JSONDecodeError:
                        logger.warning(f"Failed to parse body as JSON: {body_content}")
                elif isinstance(body_content, dict) and 'params' in body_content:
                    params = body_content.get('params', {})
                    logger.info(f"Using params from body.params object: {json.dumps(params, default=str)}")
                
                # If still no params, check for other parameter names in the body
                if not params:
                    for param_name, param_value in body_content.items():
                        # Skip known non-param fields
                        if param_name in ['service', 'operation', 'region', 'account_id']:
                            continue
                        
                        if not isinstance(param_value, (dict, list)) and (
                                param_name.endswith('_params') or
                                param_name.endswith('Parameters') or
                                param_name == 'params'):
                            try:
                                # Try to parse JSON string params
                                if isinstance(param_value, str):
                                    parsed_value = json.loads(param_value)
                                    params = parsed_value
                                    logger.info(f"Parsed {param_name} as JSON: {json.dumps(params, default=str)}")
                                    break
                            except json.JSONDecodeError:
                                continue
                    
                    # If still no params, use the entire body as params
                    if not params and isinstance(body_content, dict):
                        params = body_content
                        logger.info(f"Using entire body as params: {json.dumps(params, default=str)}")
            
            # Case 2: Direct API call - params are in the requestBody directly
            elif isinstance(request_body, dict):
                if 'params' in request_body:
                    params = request_body.get('params', {})
                    logger.info(f"Using params from requestBody.params: {json.dumps(params, default=str)}")
                else:
                    # Use the entire requestBody as params
                    params = request_body
                    logger.info(f"Using entire requestBody as params: {json.dumps(params, default=str)}")
    
    # Extract required parameters
    service = param_dict.get('service', '')
    operation = param_dict.get('operation', '')
    region = param_dict.get('region', os.environ.get('AWS_REGION', 'us-east-1'))
    account_id = param_dict.get('account_id', '')
    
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
            
            # Return in the exact format required by Bedrock agent with function schema
            return {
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
                'response': f"Error executing AWS operation: {str(e)}",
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
