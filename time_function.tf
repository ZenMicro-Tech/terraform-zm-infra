# Time Function Lambda Configuration
# This is a dedicated Lambda function for handling time requests
# Following principle of least privilege with minimal permissions

# Archive the time function code
data "archive_file" "time_function_zip" {
  type        = "zip"
  source_dir  = "${path.module}/lambda/time_function"
  output_path = "${path.module}/lambda/build/time_function.zip"
}

# IAM role for the time function Lambda with minimal permissions
resource "aws_iam_role" "time_function_role" {
  name = "${var.app_name}-time-function-role"
  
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
    Name = "${var.app_name}-time-function-role"
  }
}

# IAM policy for CloudWatch Logs - minimal required permissions
resource "aws_iam_policy" "time_function_logs_policy" {
  name        = "${var.app_name}-time-function-logs-policy"
  description = "Policy to allow time function to write to CloudWatch Logs"
  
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
        Resource = "arn:aws:logs:*:*:log-group:/aws/lambda/${var.app_name}-time-function:*"
      }
    ]
  })
}

# Attach CloudWatch Logs policy to time function role
resource "aws_iam_role_policy_attachment" "time_function_logs_attachment" {
  role       = aws_iam_role.time_function_role.name
  policy_arn = aws_iam_policy.time_function_logs_policy.arn
}

# Time function Lambda resource
resource "aws_lambda_function" "time_function" {
  function_name    = "${var.app_name}-time-function"
  description      = "Lambda function for getting current time information"
  role             = aws_iam_role.time_function_role.arn
  handler          = "src/lambda_function.lambda_handler"
  runtime          = "python3.9"
  filename         = data.archive_file.time_function_zip.output_path
  source_code_hash = data.archive_file.time_function_zip.output_base64sha256
  timeout          = 10
  memory_size      = 128  # Minimal memory needed for time function
  
  environment {
    variables = {
      APP_NAME = var.app_name
    }
  }
  
  tags = {
    Name = "${var.app_name}-time-function"
  }
}

# Time function Lambda URL
resource "aws_lambda_function_url" "time_function_url" {
  function_name      = aws_lambda_function.time_function.function_name
  authorization_type = "NONE"
}

# Lambda permission for Bedrock agent to invoke time function
resource "aws_lambda_permission" "bedrock_time_function_invoke_permission" {
  statement_id  = "AllowBedrockTimeInvocation"
  action        = "lambda:InvokeFunction"
  function_name = aws_lambda_function.time_function.function_name
  principal     = "bedrock.amazonaws.com"
  
  # Optional: Restrict to a specific Bedrock agent
  # source_arn = aws_bedrockagent_agent.infrastructure_agent.arn
}

# Output the time function URL
output "time_function_url" {
  value = aws_lambda_function_url.time_function_url.function_url
}

output "time_function_arn" {
  value = aws_lambda_function.time_function.arn
}
