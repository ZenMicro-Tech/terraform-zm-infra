### AWS IAM for Bedrock Access from Azure Container App ###

# Null resource for triggering credential recreation
resource "null_resource" "credential_rotation_trigger" {
  triggers = {
    # Change var.credential_rotation_trigger to force credential recreation
    rotate_credentials = local.force_recreate_credentials
  }
}

# Manual credential rotation trigger variable for forcing credential recreation
locals {
  force_recreate_credentials = var.credential_rotation_trigger
}

# Create IAM role for Bedrock access
resource "aws_iam_role" "bedrock_role" {
  name = "${var.app_name}-bedrock-role"

  # Allow specific access with API keys instead of assuming role
  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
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
    Name = "${var.app_name}-bedrock-role"
  }
}

# Get current AWS account ID
data "aws_caller_identity" "current" {}


# Create IAM user for programmatic access
resource "aws_iam_user" "bedrock_user" {
  name = "${var.app_name}-bedrock-user"
}

# Create access keys for the IAM user
resource "aws_iam_access_key" "bedrock_access_key" {
  user = aws_iam_user.bedrock_user.name
  
  lifecycle {
    replace_triggered_by = [
      # This will recreate the access key when you change var.credential_rotation_trigger
      null_resource.credential_rotation_trigger.id
    ]
  }
}

# Create a policy for direct Bedrock access with least privilege
resource "aws_iam_user_policy" "bedrock_direct_access" {
  name = "${var.app_name}-bedrock-direct-policy"
  user = aws_iam_user.bedrock_user.name

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = concat(
      [
        # Foundation model access - limited to specific models
        {
          Action = [
            "bedrock:InvokeModel",
            "bedrock:InvokeModelWithResponseStream",
            "bedrock-runtime:InvokeModel",
            "bedrock-runtime:InvokeModelWithResponseStream"
          ]
          Effect = "Allow"
          Resource = [
            "arn:aws:bedrock:us-east-1::foundation-model/amazon.nova-pro-v1:0",
            "arn:aws:bedrock:us-east-1::foundation-model/anthropic.claude-3-5-sonnet-20240620-v1:0",
            "arn:aws:bedrock:us-east-1::foundation-model/anthropic.claude-3-5-haiku-20241022-v1:0",
            "arn:aws:bedrock:us-east-1::foundation-model/anthropic.claude-3-5-sonnet-20241022-v2:0"
          ]
        },
        # Limited reading permissions - only what's needed for model discovery
        {
          Action = [
            "bedrock:ListFoundationModels"
          ]
          Effect = "Allow"
          Resource = "*"
        }
      ],
      # Agent permissions - depends on whether using classic Bedrock agent or AgentCore
      var.agentcore_enabled ? [
        {
          Action = [
            "bedrock-agentcore:InvokeAgentRuntime"
          ]
          Effect = "Allow"
          Resource = [
            aws_bedrockagentcore_agent_runtime.zenMicro[0].agent_runtime_arn,
            "${aws_bedrockagentcore_agent_runtime.zenMicro[0].agent_runtime_arn}/runtime-endpoint/DEFAULT"
          ]
        }
      ] : [
        {
          Action = [
            "bedrock:InvokeAgent",
            "bedrock-agent-runtime:InvokeAgent"
          ]
          Effect = "Allow"
          Resource = [
            "arn:aws:bedrock:${var.aws_region_env}:${data.aws_caller_identity.current.account_id}:agent/${aws_bedrockagent_agent.infrastructure_agent[0].id}",
            "arn:aws:bedrock:${var.aws_region_env}:${data.aws_caller_identity.current.account_id}:agent-alias/${aws_bedrockagent_agent.infrastructure_agent[0].id}/${aws_bedrockagent_agent_alias.production[0].id}",
            "arn:aws:bedrock:${var.aws_region_env}:${data.aws_caller_identity.current.account_id}:agent-alias/${aws_bedrockagent_agent.infrastructure_agent[0].id}/TSTALIASID"
          ]
        }
      ]
    )
  })
}

# Attach policy to allow assuming the bedrock role - with specific resource
resource "aws_iam_user_policy" "assume_role_policy" {
  name = "${var.app_name}-assume-role-policy"
  user = aws_iam_user.bedrock_user.name
  
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Action = "sts:AssumeRole"
        Effect = "Allow"
        Resource = aws_iam_role.bedrock_role.arn
      }
    ]
  })
}

# Lambda execution role policy management permissions for Bedrock user
resource "aws_iam_user_policy" "lambda_policy_management" {
  name = "${var.app_name}-lambda-policy-management"
  user = aws_iam_user.bedrock_user.name
  
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Action = [
          "iam:AttachRolePolicy",
          "iam:PutRolePolicy",
          "iam:CreatePolicy",
          "iam:DetachRolePolicy",
          "iam:DeleteRolePolicy"
        ]
        Effect   = "Allow"
        Resource = aws_iam_role.lambda_execution_role.arn
      },
      {
        Action = [
          "iam:CreatePolicy",
          "iam:CreatePolicyVersion"
        ]
        Effect   = "Allow"
        Resource = "arn:aws:iam::${data.aws_caller_identity.current.account_id}:policy/${var.app_name}-lambda-*"
      },
      {
        Action = [
          "iam:ListPolicies",
          "iam:GetPolicy",
          "iam:GetPolicyVersion",
          "iam:ListRolePolicies",
          "iam:ListAttachedRolePolicies",
          "iam:GetRolePolicy"
        ]
        Effect   = "Allow"
        Resource = "*"
      }
    ]
  })
}

# Allow Bedrock user to assume the Lambda execution role
resource "aws_iam_user_policy" "assume_lambda_role_policy" {
  name = "${var.app_name}-assume-lambda-role-policy"
  user = aws_iam_user.bedrock_user.name
  
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Action = "sts:AssumeRole"
        Effect = "Allow"
        Resource = aws_iam_role.lambda_execution_role.arn
      }
    ]
  })
}

