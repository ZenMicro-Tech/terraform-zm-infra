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
        Resource = [
          aws_lambda_function.agent_action_function.arn,
          "${aws_lambda_function.agent_action_function.arn}:*"
        ]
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
resource "aws_bedrockagent_agent" "infrastructure_agent" {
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

Here are some examples of how to use various AWS services:

1. Example for listing EC2 instances:
operation: "describe_instances"
service: "ec2"
region: "us-east-1"
account_id: "317854062222"

2. Example for getting S3 buckets:
operation: "list_buckets"
service: "s3"
region: "us-east-1"
account_id: "317854062222"

3. Example for analyzing costs with Cost Explorer:
operation: "get_cost_and_usage"
service: "ce"
region: "us-east-1"
account_id: "317854062222"
request_body: "{\"TimePeriod\":{\"Start\":\"2024-04-01\",\"End\":\"2024-05-01\"},\"Granularity\":\"MONTHLY\",\"Metrics\":[\"UnblendedCost\"],\"GroupBy\":[{\"Type\":\"DIMENSION\",\"Key\":\"SERVICE\"}]}"

4. Example for checking CloudWatch metrics:
operation: "list_metrics"
service: "cloudwatch"
region: "us-east-1"
account_id: "317854062222"
request_body: "{\"Namespace\":\"AWS/EC2\"}"

If the user does not provide an account ID, use account: 317854062222.
If the user does not provide a region, use region us-east-1.

If you need to use the time function, use the following parameters:
operation: "getCurrentTime"
timezone: "America/New_York"

If you get an error from the action group, examine the error and try to rerun the action group based on the feedback from the error.
If you are still having issues, provide the error message to the user.
  EOT

  depends_on = [
    aws_lambda_function.agent_action_function,
    aws_iam_role_policy_attachment.bedrock_agent_lambda_attachment,
    aws_iam_role_policy_attachment.bedrock_agent_model_attachment,
    aws_iam_role_policy_attachment.bedrock_agent_logs_attachment
  ]
}
# Action groups are defined in bedrock_action_groups.tf

# Alias resource that references the prepared agent
resource "aws_bedrockagent_agent_alias" "production" {
  agent_id         = aws_bedrockagent_agent.infrastructure_agent.id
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
  value = aws_lambda_function.agent_action_function.arn
}

output "bedrock_agent_id" {
  value = aws_bedrockagent_agent.infrastructure_agent.id
}

output "bedrock_agent_alias_id" {
  value = aws_bedrockagent_agent_alias.production.id
}
