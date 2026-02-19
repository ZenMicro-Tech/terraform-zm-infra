### MCP Server Lambda Infrastructure ###

# Track source files for change detection
locals {
  mcp_lambda_src_path  = "${path.module}/lambda/mcp_function"
  mcp_lambda_src_files = fileset(local.mcp_lambda_src_path, "**/*.py")
  mcp_lambda_src_hash  = sha256(join("", [for f in local.mcp_lambda_src_files : filesha256("${local.mcp_lambda_src_path}/${f}")]))
  mcp_lambda_zip_path  = "${path.module}/lambda/build/mcp_function.zip"
}

# Build the deployment package with all dependencies using Docker
resource "null_resource" "mcp_build" {
  count = var.enable_mcp_server ? 1 : 0

  triggers = {
    source_hash = local.mcp_lambda_src_hash
  }

  provisioner "local-exec" {
    command     = "bash build.sh"
    working_dir = local.mcp_lambda_src_path
  }
}

# MCP Lambda function resource
resource "aws_lambda_function" "mcp_function" {
  count            = var.enable_mcp_server ? 1 : 0
  function_name    = "${var.app_name}-mcp-api"
  filename         = local.mcp_lambda_zip_path
  source_code_hash = local.mcp_lambda_src_hash
  role             = aws_iam_role.lambda_execution_role.arn
  handler          = "main.handler"
  runtime          = "python3.12"
  timeout          = var.mcp_lambda_timeout
  memory_size      = var.mcp_lambda_memory_size

  environment {
    variables = {
      APP_NAME = var.app_name
      AWS_ACCOUNT_ID = data.aws_caller_identity.current.account_id
      # Extract domain from AUTH0_ISSUER_BASE_URL by removing "https://"
      AUTH0_DOMAIN = replace(var.auth0_issuer_base_url, "https://", "")
      AUTH0_AUDIENCE = var.auth0_audience
      # DynamoDB table name for user account lookup
      DYNAMODB_USER_TABLE_NAME = aws_dynamodb_table.zenmicro_users.name
    }
  }

  tags = {
    Name = "${var.app_name}-mcp-api"
  }

  depends_on = [null_resource.mcp_build[0]]
}

# Lambda Function URL for MCP server
resource "aws_lambda_function_url" "mcp_function_url" {
  count              = var.enable_mcp_server ? 1 : 0
  function_name      = aws_lambda_function.mcp_function[0].function_name
  authorization_type = "NONE"

  cors {
    allow_origins = ["*"]
    allow_methods = ["POST", "GET"]
    allow_headers = ["Authorization", "Content-Type"]
    max_age       = 86400
  }
}

# Lambda permission for public invocation via Function URL
resource "aws_lambda_permission" "mcp_function_url_permission" {
  count         = var.enable_mcp_server ? 1 : 0
  statement_id  = "AllowFunctionURL"
  action        = "lambda:InvokeFunctionUrl"
  function_name = aws_lambda_function.mcp_function[0].function_name
  principal     = "*"

  function_url_auth_type = "NONE"
}
