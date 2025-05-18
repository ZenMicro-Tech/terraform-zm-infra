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
      },
      {
        Action = "sts:AssumeRole"
        Effect = "Allow"
        Principal = {
          AWS = "arn:aws:iam::${data.aws_caller_identity.current.account_id}:user/${aws_iam_user.bedrock_user.name}"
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

# Attach AWS read-only managed policy to Lambda role
resource "aws_iam_role_policy_attachment" "lambda_aws_readonly_access" {
  role       = aws_iam_role.lambda_execution_role.name
  policy_arn = "arn:aws:iam::aws:policy/ReadOnlyAccess"
}

# Attach basic execution policy to Lambda role
resource "aws_iam_role_policy_attachment" "lambda_basic_execution_attachment" {
  role       = aws_iam_role.lambda_execution_role.name
  policy_arn = aws_iam_policy.lambda_basic_execution.arn
}

# Create a hash of all files in the lambda/aws_function directory
locals {
  lambda_src_path = "${path.module}/lambda/aws_function"
  # Include all files (not just Python files) to pick up the installed packages
  lambda_src_files = fileset(local.lambda_src_path, "**/*")
}

# Archive file for Lambda function code
data "archive_file" "lambda_zip" {
  type        = "zip"
  output_path = "${path.module}/lambda/build/aws_function.zip"
  source_dir  = local.lambda_src_path
  
  # This ensures the archive is recreated when source files change
  depends_on = [local.lambda_src_files]
}

# Lambda function resource
resource "aws_lambda_function" "agent_action_function" {
  function_name    = "${var.app_name}-agent-action"
  filename         = data.archive_file.lambda_zip.output_path
  source_code_hash = data.archive_file.lambda_zip.output_base64sha256  # This will trigger redeployment when code changes
  role             = aws_iam_role.lambda_execution_role.arn
  handler          = "src/lambda_function.lambda_handler"
  runtime          = "python3.12"
  timeout          = 30
  memory_size      = 256
  
  environment {
    variables = {
      APP_NAME = var.app_name,
      AWS_ACCOUNT_ID = data.aws_caller_identity.current.account_id,
      CROSS_ACCOUNT_ROLE_NAME = "CrossAccountAccessRole",
      # Extract domain from AUTH0_ISSUER_BASE_URL by removing "https://"
      AUTH0_DOMAIN = replace(
        [for env in var.environment_variables : env.value if env.name == "AUTH0_ISSUER_BASE_URL"][0],
        "https://", ""
      ),
      # Get AUTH0_AUDIENCE from the environment_variables list
      AUTH0_AUDIENCE = [for env in var.environment_variables : env.value if env.name == "AUTH0_AUDIENCE"][0],
      # DynamoDB table name for user account lookup
      DYNAMODB_USER_TABLE_NAME = aws_dynamodb_table.zenmicro_users.name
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

# Output information about the Lambda deployment
output "lambda_deployment_info" {
  value = {
    function_name = aws_lambda_function.agent_action_function.function_name
    last_modified = aws_lambda_function.agent_action_function.last_modified
    version       = aws_lambda_function.agent_action_function.version
    source_code_size = aws_lambda_function.agent_action_function.source_code_size
  }
}
