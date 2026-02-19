### AWS Bedrock Agent Action Groups ###

# IAM policy for Bedrock to invoke the time function Lambda
resource "aws_iam_policy" "bedrock_time_lambda_policy" {
  name        = "${var.app_name}-bedrock-time-lambda-policy"
  description = "Policy to allow Bedrock to invoke time function Lambda"
  
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Action = "lambda:InvokeFunction"
        Effect = "Allow"
        Resource = [
          aws_lambda_function.time_function.arn,
          "${aws_lambda_function.time_function.arn}:*"
        ]
      }
    ]
  })
}

# Attach time Lambda invocation policy to Bedrock agent role
resource "aws_iam_role_policy_attachment" "bedrock_time_lambda_attachment" {
  role       = aws_iam_role.bedrock_agent_role.name
  policy_arn = aws_iam_policy.bedrock_time_lambda_policy.arn
}

# AWS Service Operations Action Group
# Only created for Bedrock Agent (not AgentCore)
resource "aws_bedrockagent_agent_action_group" "infrastructure_actions" {
  count                      = (var.enable_mcp_server && !var.agentcore_enabled) ? 1 : 0
  action_group_name          = "InfrastructureActions"
  agent_id                   = aws_bedrockagent_agent.infrastructure_agent[0].id
  agent_version              = "DRAFT"
  description                = "Actions for managing and querying infrastructure resources"
  skip_resource_in_use_check = true

  action_group_executor {
    lambda = aws_lambda_function.mcp_function[0].arn
  }

  # Use function_schema with parameter definitions
  function_schema {
    member_functions {
      functions {
        name        = "executeAwsOperation"
        description = "Execute any AWS service operation using the AWS SDK in the specified account"
        
        parameters {
          map_block_key = "service"
          type          = "string"
          description   = "AWS boto3 service name (e.g. ec2, s3, iam)"
          required      = true
        }
        
        parameters {
          map_block_key = "operation"
          type          = "string"
          description   = "AWS boto3 service operation to execute (e.g. describe_instances, list_buckets)"
          required      = true
        }
        
        parameters {
          map_block_key = "region"
          type          = "string"
          description   = "AWS region to execute the operation in (defaults to us-east-1 if not specified)"
          required      = false
        }
        
        parameters {
          map_block_key = "account_id"
          type          = "string"
          description   = "AWS account ID to execute the operation in (defaults to 317854062222 if not specified)"
          required      = false
        }

        parameters {
          map_block_key = "access_token"
          type          = "string"
          description   = "Client access token for authentication"
          required      = true
        }

        parameters {
          map_block_key = "request_body"
          type          = "string"
          description   = "Request body to pass to the AWS operation (JSON string)"
          required      = false
        }
      }
    }
  }
  
  lifecycle {
    create_before_destroy = true
  }
  
  depends_on = [
    aws_lambda_function.mcp_function,
    aws_iam_role_policy_attachment.bedrock_agent_lambda_attachment
  ]
}

# Time-specific action group for Bedrock agent
# Only created for Bedrock Agent (not AgentCore)
resource "aws_bedrockagent_agent_action_group" "time_actions" {
  count             = var.agentcore_enabled ? 0 : 1
  action_group_name = "TimeActions"
  agent_id          = aws_bedrockagent_agent.infrastructure_agent[0].id
  agent_version     = "DRAFT"
  description       = "Actions for getting current time information"
  
  action_group_executor {
    lambda = aws_lambda_function.time_function.arn
  }

  # Use function_schema to match the infrastructure action group style
  function_schema {
    member_functions {
      functions {
        name        = "getCurrentTime"
        description = "Get the current time in various formats and timezones"
        
        parameters {
          map_block_key = "timezone"
          type          = "string"
          description   = "Optional timezone to include in response (e.g. America/New_York, Europe/London)"
          required      = false
        }
      }
    }
  }
  
  lifecycle {
    create_before_destroy = true
  }
  
  depends_on = [
    aws_lambda_function.time_function,
    aws_iam_role_policy_attachment.bedrock_time_lambda_attachment
  ]
}
