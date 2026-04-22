import json
import logging
import boto3
import botocore.exceptions

from config import settings

logger = logging.getLogger(__name__)


def get_boto3_client(service: str, region: str, account_id: str = None):
    """
    Get a boto3 client for the specified service and region.
    If account_id is provided and different from the current account, assumes the ZenmicroCustomerRole
    in the target account for cross-account access.

    Args:
        service (str): AWS service name for boto3 client (e.g., 'ec2', 's3')
        region (str): AWS region (e.g., 'us-east-1')
        account_id (str, optional): Target AWS account ID for cross-account access

    Returns:
        boto3.client: Configured boto3 client
    """
    logger.info(f"Creating boto3 client for service {service} in region {region}")

    # Get the current account ID from settings or environment
    current_account_id = settings.AWS_ACCOUNT_ID

    # If no account_id specified or it matches the current account, use default credentials
    if not account_id or account_id == current_account_id:
        logger.info(f"Using default credentials for service {service} in region {region}")
        return boto3.client(service, region_name=region)

    # For cross-account access, assume the ZenmicroCustomerRole in the target account
    role_arn = f"arn:aws:iam::{account_id}:role/ZenmicroCustomerRole"
    logger.info(f"Assuming role {role_arn} for cross-account access to account {account_id}")

    try:
        sts_client = boto3.client('sts')
        assumed_role = sts_client.assume_role(
            RoleArn=role_arn,
            RoleSessionName="ZenmicroAICrossAccountAccess"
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


def get_user_account_id(email: str) -> str:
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
        table_name = settings.DYNAMODB_USER_TABLE_NAME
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


def execute_aws_operation(client, operation: str, params: dict):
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

        # Handle StreamingBody objects (e.g., from Bedrock invoke_model)
        if 'body' in response and hasattr(response['body'], 'read'):
            # Read the streaming body and decode it
            body_bytes = response['body'].read()
            body_string = body_bytes.decode('utf-8')

            # Replace the StreamingBody with the actual content
            response['body'] = body_string

            logger.info("Converted StreamingBody to string")

        # Filter out binary responses and datetime objects for JSON serialization
        return json.loads(json.dumps(response, default=str))
    except (AttributeError, TypeError) as e:
        logger.error(f"Invalid operation or parameters: {str(e)}")
        raise
    except botocore.exceptions.ClientError as e:
        logger.error(f"AWS API error: {str(e)}")
        raise
