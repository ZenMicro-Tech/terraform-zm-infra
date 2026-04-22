### AWS Bedrock AgentCore Configuration ###
# (Variables defined in variables.tf)

# Track source files for change detection
locals {
  agentcore_src_path  = "${path.module}/lambda/agentcore_function"
  agentcore_src_files = fileset(local.agentcore_src_path, "**/*.py")
  agentcore_src_hash  = sha256(join("", [for f in local.agentcore_src_files : filesha256("${local.agentcore_src_path}/${f}")]))
  agentcore_zip_path  = "${path.module}/lambda/build/agentcore_function.zip"
}

# Build the deployment package with all dependencies using Docker
resource "null_resource" "agentcore_build" {
  count = var.agentcore_enabled ? 1 : 0

  triggers = {
    source_hash = local.agentcore_src_hash
  }

  provisioner "local-exec" {
    command     = "bash build.sh"
    working_dir = local.agentcore_src_path
  }
}

# S3 bucket for AgentCore code deployment
resource "aws_s3_bucket" "agentcore_code" {
  count  = var.agentcore_enabled ? 1 : 0
  bucket = "${var.app_name}-agentcore-code-${data.aws_caller_identity.current.account_id}"

  tags = {
    Name = "${var.app_name}-agentcore-code"
  }
}

# Block public access to the bucket
resource "aws_s3_bucket_public_access_block" "agentcore_code_pab" {
  count  = var.agentcore_enabled ? 1 : 0
  bucket = aws_s3_bucket.agentcore_code[0].id

  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

# Upload AgentCore code to S3
resource "aws_s3_object" "agentcore_code_upload" {
  count      = var.agentcore_enabled ? 1 : 0
  bucket     = aws_s3_bucket.agentcore_code[0].id
  key        = "agentcore_source.zip"
  source     = local.agentcore_zip_path
  etag       = local.agentcore_src_hash

  depends_on = [
    aws_s3_bucket_public_access_block.agentcore_code_pab[0],
    null_resource.agentcore_build[0]
  ]
}

# IAM role for AgentCore execution
resource "aws_iam_role" "agentcore_execution_role" {
  count = var.agentcore_enabled ? 1 : 0
  name  = "${var.app_name}-agentcore-execution-role"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Action = "sts:AssumeRole"
        Effect = "Allow"
        Principal = {
          Service = "bedrock-agentcore.amazonaws.com"
        }
      }
    ]
  })

  tags = {
    Name = "${var.app_name}-agentcore-execution-role"
  }
}

# Policy for AgentCore to access MCP Lambda
resource "aws_iam_policy" "agentcore_mcp_access" {
  count       = var.agentcore_enabled ? 1 : 0
  name        = "${var.app_name}-agentcore-mcp-access"
  description = "Policy for AgentCore to invoke MCP Lambda"

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Action = [
          "lambda:InvokeFunction",
          "lambda:InvokeFunctionUrl"
        ]
        Effect   = "Allow"
        Resource = var.enable_mcp_server ? [
          aws_lambda_function.mcp_function[0].arn,
          "${aws_lambda_function.mcp_function[0].arn}:*"
        ] : []
      }
    ]
  })
}

# Policy for AgentCore to access Bedrock
resource "aws_iam_policy" "agentcore_bedrock_access" {
  count       = var.agentcore_enabled ? 1 : 0
  name        = "${var.app_name}-agentcore-bedrock-access"
  description = "Policy for AgentCore to invoke Bedrock models"

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Action = [
          "bedrock:InvokeModel",
          "bedrock:InvokeModelWithResponseStream",
          "bedrock-agentcore:*"
        ]
        Effect   = "Allow"
        Resource = "*"
      }
    ]
  })
}

# Policy for AgentCore to access DynamoDB memory
resource "aws_iam_policy" "agentcore_dynamodb_access" {
  count       = var.agentcore_enabled ? 1 : 0
  name        = "${var.app_name}-agentcore-dynamodb-access"
  description = "Policy for AgentCore to access memory DynamoDB tables"

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Action = [
          "dynamodb:GetItem",
          "dynamodb:PutItem",
          "dynamodb:UpdateItem",
          "dynamodb:Query",
          "dynamodb:Scan",
          "dynamodb:DescribeTable"
        ]
        Effect   = "Allow"
        Resource = "*"
      }
    ]
  })
}

# Policy for CloudWatch Logs
resource "aws_iam_policy" "agentcore_logs_policy" {
  count       = var.agentcore_enabled ? 1 : 0
  name        = "${var.app_name}-agentcore-logs-policy"
  description = "Policy for AgentCore to write logs"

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

# Attach policies to AgentCore role
resource "aws_iam_role_policy_attachment" "agentcore_mcp_attachment" {
  count      = var.agentcore_enabled ? 1 : 0
  role       = aws_iam_role.agentcore_execution_role[0].name
  policy_arn = aws_iam_policy.agentcore_mcp_access[0].arn
}

resource "aws_iam_role_policy_attachment" "agentcore_bedrock_attachment" {
  count      = var.agentcore_enabled ? 1 : 0
  role       = aws_iam_role.agentcore_execution_role[0].name
  policy_arn = aws_iam_policy.agentcore_bedrock_access[0].arn
}

resource "aws_iam_role_policy_attachment" "agentcore_dynamodb_attachment" {
  count      = var.agentcore_enabled ? 1 : 0
  role       = aws_iam_role.agentcore_execution_role[0].name
  policy_arn = aws_iam_policy.agentcore_dynamodb_access[0].arn
}

resource "aws_iam_role_policy_attachment" "agentcore_logs_attachment" {
  count      = var.agentcore_enabled ? 1 : 0
  role       = aws_iam_role.agentcore_execution_role[0].name
  policy_arn = aws_iam_policy.agentcore_logs_policy[0].arn
}

# AgentCore Memory
resource "aws_bedrockagentcore_memory" "zenMicro" {
  count                = var.agentcore_enabled ? 1 : 0
  name                 = "${replace(var.app_name, "-", "_")}_${var.agentcore_agent_name}_mem"
  description          = "Memory for ${var.app_name} ${var.agentcore_agent_name} agent"
  event_expiry_duration = 30

  tags = {
    Name = "${var.app_name}-${var.agentcore_agent_name}_mem"
  }
}

# Outputs for AgentCore
output "agentcore_execution_role_arn" {
  description = "ARN of AgentCore execution role - use this to deploy the agent"
  value       = var.agentcore_enabled ? aws_iam_role.agentcore_execution_role[0].arn : null
}

output "agentcore_code_bucket" {
  description = "S3 bucket containing AgentCore source code"
  value       = var.agentcore_enabled ? aws_s3_bucket.agentcore_code[0].id : null
}

output "agentcore_code_object_key" {
  description = "S3 object key for AgentCore source code"
  value       = var.agentcore_enabled ? aws_s3_object.agentcore_code_upload[0].key : null
}

# CloudWatch Log Group for AgentCore
resource "aws_cloudwatch_log_group" "agentcore_logs" {
  count             = var.agentcore_enabled ? 1 : 0
  name              = "/aws/bedrock/agentcore/${var.app_name}-${var.agentcore_agent_name}"
  retention_in_days = 7

  tags = {
    Name = "${var.app_name}-${var.agentcore_agent_name}-logs"
  }
}

# Bedrock AgentCore Agent Runtime
resource "aws_bedrockagentcore_agent_runtime" "zenMicro" {
  count              = var.agentcore_enabled ? 1 : 0
  agent_runtime_name = "${replace(var.app_name, "-", "_")}_${var.agentcore_agent_name}"
  role_arn           = aws_iam_role.agentcore_execution_role[0].arn
  description        = "ZenMicro Infrastructure Assistant AgentCore Runtime"

  agent_runtime_artifact {
    code_configuration {
      entry_point = ["opentelemetry-instrument", "src/main.py"]
      runtime     = "PYTHON_3_13"
      code {
        s3 {
          bucket = aws_s3_bucket.agentcore_code[0].id
          prefix = aws_s3_object.agentcore_code_upload[0].key
        }
      }
    }
  }

  # Network configuration is required
  network_configuration {
    network_mode = "PUBLIC"
  }

  environment_variables = {
    APP_NAME                       = var.app_name
    AWS_ACCOUNT_ID                 = data.aws_caller_identity.current.account_id
    AUTH0_DOMAIN                   = replace(var.auth0_issuer_base_url, "https://", "")
    AUTH0_AUDIENCE                 = var.auth0_audience
    DYNAMODB_USER_TABLE_NAME       = aws_dynamodb_table.zenmicro_users.name
    MCP_LAMBDA_URL                 = var.enable_mcp_server ? "${aws_lambda_function_url.mcp_function_url[0].function_url}mcp" : ""
    MEMORY_ID                      = aws_bedrockagentcore_memory.zenMicro[0].id
  }

  tags = {
    Name = var.agentcore_agent_name
  }

  depends_on = [
    aws_s3_object.agentcore_code_upload,
    aws_iam_role_policy_attachment.agentcore_bedrock_attachment
  ]
}

# Outputs
output "agentcore_agent_id" {
  description = "AgentCore agent runtime ID"
  value       = var.agentcore_enabled ? aws_bedrockagentcore_agent_runtime.zenMicro[0].agent_runtime_id : null
}

output "agentcore_agent_arn" {
  description = "AgentCore agent runtime ARN"
  value       = var.agentcore_enabled ? aws_bedrockagentcore_agent_runtime.zenMicro[0].agent_runtime_arn : null
}

output "agentcore_deployment_info" {
  description = "Configuration for AgentCore deployment"
  value = var.agentcore_enabled ? {
    agent_runtime_id   = aws_bedrockagentcore_agent_runtime.zenMicro[0].agent_runtime_id
    agent_runtime_arn  = aws_bedrockagentcore_agent_runtime.zenMicro[0].agent_runtime_arn
    agent_name         = var.agentcore_agent_name
    execution_role_arn = aws_iam_role.agentcore_execution_role[0].arn
    source_bucket      = aws_s3_bucket.agentcore_code[0].id
    source_key         = aws_s3_object.agentcore_code_upload[0].key
    mcp_lambda_url     = var.enable_mcp_server ? aws_lambda_function_url.mcp_function_url[0].function_url : ""
    log_group_name     = aws_cloudwatch_log_group.agentcore_logs[0].name
    region             = var.aws_region_env
  } : null
}

output "agentcore_log_group_name" {
  description = "CloudWatch Log Group for AgentCore agent runtime"
  value       = var.agentcore_enabled ? aws_cloudwatch_log_group.agentcore_logs[0].name : null
}

output "agentcore_memory_id" {
  description = "AgentCore memory ID"
  value       = var.agentcore_enabled ? aws_bedrockagentcore_memory.zenMicro[0].id : null
}
