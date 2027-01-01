### Lambda Function for Bedrock Agent Action Group ###

# Lambda execution role
resource "aws_iam_role" "lambda_execution_role" {
  name = "${var.app_name}-lambda-execution-role"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = concat([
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
    ], local.app_oidc_enabled ? [
      {
        Action = "sts:AssumeRole"
        Effect = "Allow"
        Principal = {
          AWS = aws_iam_role.app_role[0].arn
        }
      }
    ] : [])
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

# Agent action function now uses the MCP Lambda when enabled
# This creates an alias that points to the MCP Lambda for Bedrock compatibility
locals {
  # Use MCP Lambda when enabled, otherwise fall back to old aws_function
  agent_action_function_name = var.enable_mcp_server ? (aws_lambda_function.mcp_function[0].function_name) : ""
  agent_action_function_arn  = var.enable_mcp_server ? (aws_lambda_function.mcp_function[0].arn) : ""
}

# Lambda permission for Bedrock agent (applied to MCP Lambda when enabled)
resource "aws_lambda_permission" "bedrock_agent_invoke_permission" {
  count         = var.enable_mcp_server ? 1 : 0
  statement_id  = "AllowBedrockAgentInvocation"
  action        = "lambda:InvokeFunction"
  function_name = aws_lambda_function.mcp_function[0].function_name
  principal     = "bedrock.amazonaws.com"
}

# Output the Lambda function details
output "lambda_function_url" {
  value       = var.enable_mcp_server ? aws_lambda_function_url.mcp_function_url[0].function_url : "MCP Server disabled"
  description = "Lambda Function URL for agent action handler"
}

output "lambda_deployment_info" {
  value = var.enable_mcp_server ? {
    function_name    = aws_lambda_function.mcp_function[0].function_name
    last_modified    = aws_lambda_function.mcp_function[0].last_modified
    version          = aws_lambda_function.mcp_function[0].version
    source_code_size = aws_lambda_function.mcp_function[0].source_code_size
  } : null
  description = "Deployment information for the agent action Lambda function"
}
