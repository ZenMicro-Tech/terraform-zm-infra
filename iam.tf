### AWS IAM for Bedrock Access from Azure Container App ###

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
          AWS = "*" # Will be restricted by direct access key usage
        }
      }
    ]
  })

  tags = {
    Name = "${var.app_name}-bedrock-role"
  }
}

# Create Bedrock policy for Amazon Nova Pro access
resource "aws_iam_policy" "bedrock_policy" {
  name        = "${var.app_name}-bedrock-policy"
  description = "Policy to allow access to Bedrock Amazon Nova Pro model"
  
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Action = [
          "bedrock:InvokeModel",
          "bedrock:InvokeModelWithResponseStream"
        ]
        Effect = "Allow"
        Resource = "arn:aws:bedrock:us-east-1::foundation-model/amazon.nova-pro-v1:0"
      },
      {
        Action = [
          "bedrock:GetModelInvocationLoggingConfiguration",
          "bedrock:ListFoundationModels",
          "bedrock:ListTagsForResource"
        ]
        Effect = "Allow"
        Resource = "*"
      }
    ]
  })
}

# Attach Bedrock policy to the role
resource "aws_iam_role_policy_attachment" "bedrock_policy_attachment" {
  role       = aws_iam_role.bedrock_role.name
  policy_arn = aws_iam_policy.bedrock_policy.arn
}

# Create IAM user for programmatic access
resource "aws_iam_user" "bedrock_user" {
  name = "genai-infrastructure-chatbot-bedrock-user"
}

# Create access keys for the IAM user
resource "aws_iam_access_key" "bedrock_access_key" {
  user = aws_iam_user.bedrock_user.name
}

# Create a policy for direct Bedrock access
resource "aws_iam_user_policy" "bedrock_direct_access" {
  name = "genai-infrastructure-chatbot-bedrock-direct-policy"
  user = aws_iam_user.bedrock_user.name
  
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      # Foundation model access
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
          "arn:aws:bedrock:us-east-1::foundation-model/anthropic.claude-3-5-sonnet-20240620-v1:0"
        ]
      },
      # General Bedrock permissions
      {
        Action = [
          "bedrock:GetModelInvocationLoggingConfiguration",
          "bedrock:ListFoundationModels",
          "bedrock:ListTagsForResource",
          "bedrock:ListCustomModels"
        ]
        Effect = "Allow"
        Resource = "*"
      },
      # Full agent permissions - comprehensive set
      {
        Action = [
          "bedrock:InvokeAgent",
          "bedrock-agent:InvokeAgent",
          "bedrock-agent-runtime:InvokeAgent",
          "bedrock-agent-runtime:*",
          "bedrock:GetAgent",
          "bedrock:GetAgentAction",
          "bedrock:GetAgentActionGroup",
          "bedrock:GetAgentAlias",
          "bedrock:GetAgentKnowledgeBase",
          "bedrock:GetAgentVersion",
          "bedrock:ListAgentActionGroups",
          "bedrock:ListAgentAliases",
          "bedrock:ListAgentKnowledgeBases",
          "bedrock:ListAgentVersions",
          "bedrock:ListAgents",
          "bedrock-agent-runtime:RetrieveAndGenerate",
          "bedrock-agent-runtime:Retrieve",
          "bedrock-agent-runtime:StartIngestionJob"
        ]
        Effect = "Allow"
        Resource = "*"
      },
      # Specific agent permissions for exact agent and alias
      {
        Action = [
          "bedrock-agent-runtime:InvokeAgent"
        ]
        Effect = "Allow"
        Resource = [
          "arn:aws:bedrock:us-east-1:317854062222:agent/96JOHG7JPT",
          "arn:aws:bedrock:us-east-1:317854062222:agent-alias/96JOHG7JPT/VOTF2VIEDL"
        ]
      }
    ]
  })
}

# Attach policy to allow assuming the bedrock role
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

resource "aws_iam_role" "app_role" {
  name = "${var.app_name}-role"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Action = "sts:AssumeRole"
        Effect = "Allow"
        Principal = {
          Service = [
            "apprunner.amazonaws.com",
            "tasks.apprunner.amazonaws.com"
          ]
        }
      }
    ]
  })

  tags = {
    Name = "${var.app_name}-role"
  }
}

resource "aws_iam_policy" "bedrock_policy_app" {
  name        = "${var.app_name}-bedrock-policy-app"
  description = "Policy to allow access to Bedrock Amazon Nova Pro model"
  
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Action = [
          "bedrock:InvokeModel",
          "bedrock:InvokeModelWithResponseStream"
        ]
        Effect = "Allow"
        Resource = "arn:aws:bedrock:us-east-1::foundation-model/amazon.nova-pro-v1:0"
      },
      {
        Action = [
          "bedrock:GetModelInvocationLoggingConfiguration",
          "bedrock:ListFoundationModels",
          "bedrock:ListTagsForResource"
        ]
        Effect = "Allow"
        Resource = "*"
      }
    ]
  })
}

resource "aws_iam_role_policy_attachment" "bedrock_policy_attachment_app" {
  role       = aws_iam_role.app_role.name
  policy_arn = aws_iam_policy.bedrock_policy_app.arn
}

resource "aws_iam_role" "apprunner_service_role" {
  name = "${var.app_name}-apprunner-service-role"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Action = "sts:AssumeRole"
        Effect = "Allow"
        Principal = {
          Service = "build.apprunner.amazonaws.com"
        }
      }
    ]
  })

  tags = {
    Name = "${var.app_name}-apprunner-service-role"
  }
}

resource "aws_iam_role_policy_attachment" "apprunner_service_role_policy" {
  role       = aws_iam_role.apprunner_service_role.name
  policy_arn = "arn:aws:iam::aws:policy/service-role/AWSAppRunnerServicePolicyForECRAccess"
}
