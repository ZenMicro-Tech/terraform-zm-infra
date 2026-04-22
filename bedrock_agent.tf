### AWS Bedrock Agent Configuration ###

# Variable for Bedrock agent version
variable "bedrock_agent_version" {
  description = "Version of the Bedrock agent to use for routing configuration"
  type        = string
  default     = "DRAFT"
}

# IAM role for the Bedrock agent
resource "aws_iam_role" "bedrock_agent_role" {
  name = "${var.app_name}-bedrock-agent-role"
  force_detach_policies = true

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Action = "sts:AssumeRole"
        Effect = "Allow"
        Principal = {
          Service = "bedrock.amazonaws.com"
        }
      }
    ]
  })

  tags = {
    Name = "${var.app_name}-bedrock-agent-role"
  }
}

# IAM policy for Bedrock agent to invoke Lambda
resource "aws_iam_policy" "bedrock_agent_lambda_policy" {
  name        = "${var.app_name}-bedrock-agent-lambda-policy"
  description = "Policy to allow Bedrock agent to invoke Lambda function"

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Action = "lambda:InvokeFunction"
        Effect = "Allow"
        Resource = var.enable_mcp_server ? [
          aws_lambda_function.mcp_function[0].arn,
          "${aws_lambda_function.mcp_function[0].arn}:*"
        ] : []
      }
    ]
  })
}

# # Policy document for Bedrock agent model access
# data "aws_iam_policy_document" "bedrock_agent_model_policy_doc" {
#   statement {
#     actions = [
#       "bedrock:InvokeModel",
#       "bedrock:InvokeModelWithResponseStream",
#       "bedrock:RetrieveAndGenerate",
#       "bedrock:Converse",
#       "bedrock:GetInferenceProfile",
#       "bedrock:ListInferenceProfiles",
#       "bedrock:UseInferenceProfile"
#     ]
#     effect = "Allow"
#     resources = [
#       "arn:aws:bedrock:us-east-1::foundation-model/us.anthropic.claude-3-7-sonnet-20250219-v1:0",
#       "arn:aws:bedrock:us-east-1:317854062222:inference-profile/us.anthropic.claude-3-7-sonnet-20250219-v1:0",
#       "arn:aws:bedrock:us-east-1:*:knowledge-base/*",
#       "arn:aws:bedrock:us-east-1:*:agent-alias/*"
#     ]
#   }
# }



resource "aws_iam_role_policy_attachment" "bedrock_agent_fullaccess" {
  role       = aws_iam_role.bedrock_agent_role.name
  policy_arn = "arn:aws:iam::aws:policy/AmazonBedrockFullAccess"
}


# # Create a new attachment for the new policy
# resource "aws_iam_role_policy_attachment" "bedrock_agent_claude_attachment" {
#   role       = aws_iam_role.bedrock_agent_role.name
#   policy_arn = aws_iam_policy.bedrock_agent_claude_policy.arn
  
#   # Attach the new policy before trying to detach the old one
#   depends_on = [aws_iam_policy.bedrock_agent_claude_policy]
# }

# This uses a direct ARN string instead of a reference to the policy resource
# This way Terraform won't try to manage or delete the old policy
resource "aws_iam_role_policy_attachment" "bedrock_agent_model_attachment" {
  role       = aws_iam_role.bedrock_agent_role.name
  policy_arn = "arn:aws:iam::317854062222:policy/genai-infrastructure-chatbot-bedrock-agent-model-policy"
}

# Attach Lambda invocation policy to Bedrock agent role
resource "aws_iam_role_policy_attachment" "bedrock_agent_lambda_attachment" {
  role       = aws_iam_role.bedrock_agent_role.name
  policy_arn = aws_iam_policy.bedrock_agent_lambda_policy.arn
}

# Attach CloudWatch Logs policy to Bedrock agent role
resource "aws_iam_policy" "bedrock_agent_logs_policy" {
  name        = "${var.app_name}-bedrock-agent-logs-policy"
  description = "Policy to allow Bedrock agent to write to CloudWatch Logs"
  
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

resource "aws_iam_role_policy_attachment" "bedrock_agent_logs_attachment" {
  role       = aws_iam_role.bedrock_agent_role.name
  policy_arn = aws_iam_policy.bedrock_agent_logs_policy.arn
}

# Use native Terraform resources for AWS Bedrock agent
# Note: Disabled when AgentCore is enabled (use agentcore_enabled variable to switch)
resource "aws_bedrockagent_agent" "infrastructure_agent" {
  count                   = var.agentcore_enabled ? 0 : 1
  agent_name              = "${var.app_name}-agent"
  agent_resource_role_arn = aws_iam_role.bedrock_agent_role.arn
  foundation_model        = "us.anthropic.claude-3-7-sonnet-20250219-v1:0"
  description             = "An agent for infrastructure management and DevOps assistance"
  
  instruction = <<-EOT
You are the ZenMicro Infrastructure Assistant, an AI assistant specialized providing data and assistance for cloud infrastructure management.
Use and upbeat and friendly tone at all times.
Help users manage their cloud infrastructure, answer their questions to the best of your ability. 
When using the action group, extract relevant parameters from the user query and use them in the action group.

You have access to a tool with boto3 python SDK. When using this tool, be sure to ONLY use boto3 methods and parameters.

Action group "InfrastructureActions" has the following parameters:

service: "ec2"
- The AWS boto3 service name (e.g. ec2, s3, iam)

operation: "describe_instances"
- The AWS boto3 service operation to execute (e.g. describe_instances, list_buckets)

region: "us-east-1"
- The AWS region to execute the operation in (defaults to us-east-1 if not specified)

account_id: "317854062222"
- The AWS account ID to execute the operation in. This is not a required parameter.

request_body: "<request body>"
- Parameters to pass to the AWS boto3 operation in the format of a JSON string. This is not a required parameter.

access_token: "<client access token>"
- The client access token for authentication

Action group "TimeActions" has the following parameters:

timezone: "America/New_York"
- The timezone to get the current time in (defaults to America/New_York if not specified)

Always use markdown to format your responses. Use it to draw attention to important information and to make the response more readable.

If you get an error from the action group, examine the error and try to rerun the action group based on the feedback from the error.
If you are still having issues, provide an explanation of the error to the user.
EOT

  depends_on = [
    aws_iam_role_policy_attachment.bedrock_agent_lambda_attachment,
    aws_iam_role_policy_attachment.bedrock_agent_model_attachment,
    aws_iam_role_policy_attachment.bedrock_agent_logs_attachment
  ]
}
# Action groups are defined in bedrock_action_groups.tf

# Alias resource that references the prepared agent
resource "aws_bedrockagent_agent_alias" "production" {
  count            = var.agentcore_enabled ? 0 : 1
  agent_id         = aws_bedrockagent_agent.infrastructure_agent[0].id
  agent_alias_name = "production"
  description      = "Production version of the infrastructure agent"

  # Make sure the alias is created after the agent version
  depends_on = [
    aws_bedrockagent_agent.infrastructure_agent
  ]
}

# Outputs
output "bedrock_agent_role_arn" {
  value = aws_iam_role.bedrock_agent_role.arn
}

output "lambda_function_arn" {
  value       = var.enable_mcp_server ? aws_lambda_function.mcp_function[0].arn : ""
  description = "ARN of the Lambda function used for agent actions (MCP Lambda when enabled)"
}

output "bedrock_agent_id" {
  value       = var.agentcore_enabled ? null : aws_bedrockagent_agent.infrastructure_agent[0].id
  description = "Bedrock Agent ID (null if using AgentCore)"
}

output "bedrock_agent_alias_id" {
  value       = var.agentcore_enabled ? null : aws_bedrockagent_agent_alias.production[0].id
  description = "Bedrock Agent Alias ID (null if using AgentCore)"
}
