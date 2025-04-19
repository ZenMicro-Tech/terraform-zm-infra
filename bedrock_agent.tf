### AWS Bedrock Agent Configuration ###

# IAM role for the Bedrock agent
resource "aws_iam_role" "bedrock_agent_role" {
  name = "${var.app_name}-bedrock-agent-role"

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

# Policy to allow Bedrock agent to access Amazon Nova Pro model
resource "aws_iam_policy" "bedrock_agent_model_policy" {
  name        = "${var.app_name}-bedrock-agent-model-policy"
  description = "Policy to allow Bedrock agent to access Amazon Nova Pro model"
  
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Action = [
          "bedrock:InvokeModel",
          "bedrock:InvokeModelWithResponseStream"
        ]
        Effect   = "Allow"
        Resource = "arn:aws:bedrock:us-east-1::foundation-model/amazon.nova-pro-v1:0"
      }
    ]
  })
}

# Attach Lambda invocation policy to Bedrock agent role
resource "aws_iam_role_policy_attachment" "bedrock_agent_lambda_attachment" {
  role       = aws_iam_role.bedrock_agent_role.name
  policy_arn = aws_iam_policy.bedrock_agent_lambda_policy.arn
}

# Attach model access policy to Bedrock agent role
resource "aws_iam_role_policy_attachment" "bedrock_agent_model_attachment" {
  role       = aws_iam_role.bedrock_agent_role.name
  policy_arn = aws_iam_policy.bedrock_agent_model_policy.arn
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
  foundation_model        = "amazon.nova-pro-v1:0"
  description             = "An agent for infrastructure management and DevOps assistance"
  instruction             = "You are an AI assistant specialized in infrastructure management and DevOps. Help users manage their cloud infrastructure, answer questions about best practices, and provide guidance on cloud architecture. When using the action group, extract relevant parameters from the user query and use them in your API calls."
  
  depends_on = [
    aws_lambda_function.agent_action_function,
    aws_iam_role_policy_attachment.bedrock_agent_lambda_attachment,
    aws_iam_role_policy_attachment.bedrock_agent_model_attachment,
    aws_iam_role_policy_attachment.bedrock_agent_logs_attachment
  ]
}

resource "aws_bedrockagent_agent_action_group" "infrastructure_actions" {
  action_group_name = "InfrastructureActions"
  agent_id          = aws_bedrockagent_agent.infrastructure_agent.id
  agent_version     = "DRAFT"
  description       = "Actions for managing and querying infrastructure resources"
  
  action_group_executor {
    lambda = aws_lambda_function.agent_action_function.arn
  }
  
  api_schema {
    payload = jsonencode({
      "openapi" = "3.0.0",
      "info" = {
        "title" = "Infrastructure AI API",
        "version" = "1.0.0",
        "description" = "API for infrastructure management actions"
      },
      "paths" = {
        "/get-information" = {
          "post" = {
            "summary" = "Get information about a specific infrastructure topic",
            "description" = "Retrieves information about cloud services, best practices, or other infrastructure topics",
            "operationId" = "getInformation",
            "parameters" = [
              {
                "name" = "topic",
                "in" = "query",
                "description" = "The infrastructure topic to get information about",
                "required" = true,
                "schema" = {
                  "type" = "string"
                }
              }
            ],
            "responses" = {
              "200" = {
                "description" = "Information about the requested topic",
                "content" = {
                  "application/json" = {
                    "schema" = {
                      "type" = "object",
                      "properties" = {
                        "result" = {
                          "type" = "string",
                          "description" = "The requested information"
                        }
                      }
                    }
                  }
                }
              }
            }
          }
        },
        "/process-data" = {
          "post" = {
            "summary" = "Process infrastructure data",
            "description" = "Processes data related to infrastructure resources",
            "operationId" = "processData",
            "requestBody" = {
              "required" = true,
              "content" = {
                "application/json" = {
                  "schema" = {
                    "type" = "object",
                    "required" = ["items"],
                    "properties" = {
                      "items" = {
                        "type" = "array",
                        "items" = {
                          "type" = "object",
                          "properties" = {
                            "id" = {
                              "type" = "string"
                            },
                            "name" = {
                              "type" = "string"
                            },
                            "value" = {
                              "type" = "string"
                            }
                          }
                        }
                      }
                    }
                  }
                }
              }
            },
            "responses" = {
              "200" = {
                "description" = "Data processing results",
                "content" = {
                  "application/json" = {
                    "schema" = {
                      "type" = "object",
                      "properties" = {
                        "processedCount" = {
                          "type" = "integer"
                        },
                        "status" = {
                          "type" = "string"
                        }
                      }
                    }
                  }
                }
              }
            }
          }
        }
      }
    })
  }
}

# Alias resource that references the prepared agent
resource "aws_bedrockagent_agent_alias" "production" {
  agent_id         = aws_bedrockagent_agent.infrastructure_agent.id
  agent_alias_name = "production"
  description      = "Production version of the infrastructure agent"
  
  routing_configuration {
    agent_version = "2"
  }

  timeouts {
    create = "10m"
    update = "10m"
    delete = "10m"
  }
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
