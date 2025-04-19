### Lambda Function for Bedrock Agent Action Group ###

# Lambda execution role
resource "aws_iam_role" "lambda_execution_role" {
  name = "${var.app_name}-lambda-execution-role"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Action = "sts:AssumeRole"
        Effect = "Allow"
        Principal = {
          Service = "lambda.amazonaws.com"
        }
      }
    ]
  })

  tags = {
    Name = "${var.app_name}-lambda-execution-role"
  }
}

# Basic Lambda execution policy
resource "aws_iam_policy" "lambda_basic_execution" {
  name        = "${var.app_name}-lambda-basic-execution"
  description = "Basic Lambda execution policy for CloudWatch Logs"
  
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Action = [
          "logs:CreateLogGroup",
          "logs:CreateLogStream",
          "logs:PutLogEvents"
        ]
        Effect   = "Allow"
        Resource = "arn:aws:logs:*:*:*"
      }
    ]
  })
}

# Attach basic execution policy to Lambda role
resource "aws_iam_role_policy_attachment" "lambda_basic_execution_attachment" {
  role       = aws_iam_role.lambda_execution_role.name
  policy_arn = aws_iam_policy.lambda_basic_execution.arn
}

# Archive file for Lambda function code
data "archive_file" "lambda_zip" {
  type        = "zip"
  output_path = "${path.module}/lambda_function.zip"
  
  source {
    content  = <<EOF
import json
import logging
import time
import random
import os

# Configure logging
logger = logging.getLogger()
logger.setLevel(logging.INFO)

# Rate limiting implementation to avoid exceeding Bedrock quotas
class RateLimiter:
    def __init__(self, delay=1.0, max_backoff_delay=5.0, jitter=0.5):
        self.delay = float(os.environ.get('RATE_LIMIT_DELAY', delay))
        self.max_backoff_delay = float(os.environ.get('MAX_BACKOFF_DELAY', max_backoff_delay))
        self.jitter = float(os.environ.get('JITTER', jitter))
        self.last_request_time = 0

    def wait_if_needed(self):
        current_time = time.time()
        time_since_last_request = current_time - self.last_request_time
        if time_since_last_request < self.delay:
            wait_time = self.delay - time_since_last_request
            # Add random jitter to the wait time
            wait_time += random.uniform(0, self.jitter)
            # Cap at max backoff delay
            wait_time = min(wait_time, self.max_backoff_delay)
            logger.info(f"Rate limiting: waiting {wait_time:.2f} seconds to avoid exceeding Bedrock quotas")
            time.sleep(wait_time)
        self.last_request_time = time.time()

# Create a singleton rate limiter
rate_limiter = RateLimiter()

def handler(event, context):
    """
    Lambda function handler for Bedrock Agent action group.
    
    This function processes the input from the Bedrock Agent and returns a response.
    
    Args:
        event: The event data from the Bedrock Agent
        context: The Lambda context
        
    Returns:
        A JSON response that will be passed back to the Bedrock Agent
    """
    # Apply rate limiting before processing the request
    rate_limiter.wait_if_needed()
    
    logger.info("Event received: %s", json.dumps(event))
    
    # Extract the request details from the event
    api_path = event.get('apiPath', '')
    http_method = event.get('httpMethod', 'POST')  # Extract HTTP method from request
    parameters = event.get('parameters', [])
    request_body = event.get('requestBody', {})
    
    # Process parameters into a dictionary for easier access
    param_dict = {}
    for param in parameters:
        param_dict[param.get('name', '')] = param.get('value', '')
    
    response = {
        'messageVersion': '1.0',
        'response': {
            'actionGroup': event.get('actionGroup', ''),
            'apiPath': api_path,
            'httpMethod': http_method,  # Include HTTP method in response
        }
    }
    
    # Example logic to handle different API paths
    if api_path == '/get-information':
        response['response']['body'] = {
            'result': 'Here is the information you requested about: ' + param_dict.get('topic', 'unknown topic')
        }
    elif api_path == '/process-data':
        response['response']['body'] = {
            'result': 'Successfully processed the data',
            'processedItems': len(request_body.get('items', [])),
            'status': 'complete'
        }
    else:
        response['response']['body'] = {
            'result': 'Unrecognized API path: ' + api_path
        }
    
    logger.info("Response: %s", json.dumps(response))
    return response
EOF
    filename = "lambda_function.py"
  }
}

# Lambda function resource
resource "aws_lambda_function" "agent_action_function" {
  function_name    = "${var.app_name}-agent-action"
  filename         = data.archive_file.lambda_zip.output_path
  source_code_hash = data.archive_file.lambda_zip.output_base64sha256
  role             = aws_iam_role.lambda_execution_role.arn
  handler          = "lambda_function.handler"
  runtime          = "python3.12"
  timeout          = 30
  memory_size      = 256
  
  environment {
    variables = {
      APP_NAME = var.app_name
    }
  }
  
  tags = {
    Name = "${var.app_name}-agent-action"
  }
}

# Lambda function URL for invoking from Bedrock agent
resource "aws_lambda_function_url" "agent_action_url" {
  function_name      = aws_lambda_function.agent_action_function.function_name
  authorization_type = "NONE"  # Consider "AWS_IAM" for production
}

# Lambda permission for Bedrock agent
resource "aws_lambda_permission" "bedrock_agent_invoke_permission" {
  statement_id  = "AllowBedrockAgentInvocation"
  action        = "lambda:InvokeFunction"
  function_name = aws_lambda_function.agent_action_function.function_name
  principal     = "bedrock.amazonaws.com"
  
  # Optional: Restrict to a specific Bedrock agent
  # source_arn = aws_bedrockagent_agent.infrastructure_agent.arn
}

# Output the Lambda function URL
output "lambda_function_url" {
  value = aws_lambda_function_url.agent_action_url.function_url
}
