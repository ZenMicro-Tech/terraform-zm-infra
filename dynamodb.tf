# DynamoDB Table Configuration for ZenMicro User Table

# Create the DynamoDB table
resource "aws_dynamodb_table" "zenmicro_users" {
  name           = "${var.app_name}-users"
  billing_mode   = "PAY_PER_REQUEST"  # On-demand capacity mode
  hash_key       = "user_id"
  
  attribute {
    name = "user_id"
    type = "S"  # String type
  }
  
  # Add optional secondary indices if needed
  # For example, email as a secondary access pattern:
  # global_secondary_index {
  #   name               = "EmailIndex"
  #   hash_key           = "email"
  #   projection_type    = "ALL"
  # }
  # 
  # attribute {
  #   name = "email"
  #   type = "S"
  # }
  
  point_in_time_recovery {
    enabled = true  # Enable point-in-time recovery for data protection
  }
  
  server_side_encryption {
    enabled = true  # Enable server-side encryption
  }
  
  tags = {
    Name        = "${var.app_name}-users"
    Environment = "production"
  }
}

# Create the DynamoDB table for AWS accounts
resource "aws_dynamodb_table" "zenmicro_aws_accounts" {
  name           = "${var.app_name}-aws-accounts"
  billing_mode   = "PAY_PER_REQUEST"  # On-demand capacity mode
  hash_key       = "account_id"
  
  attribute {
    name = "account_id"
    type = "S"  # String type
  }
  
  # Optional secondary index for account name lookup
  # global_secondary_index {
  #   name               = "AccountNameIndex"
  #   hash_key           = "account_name"
  #   projection_type    = "ALL"
  # }
  # 
  # attribute {
  #   name = "account_name"
  #   type = "S"
  # }
  
  point_in_time_recovery {
    enabled = true  # Enable point-in-time recovery for data protection
  }
  
  server_side_encryption {
    enabled = true  # Enable server-side encryption
  }
  
  tags = {
    Name        = "${var.app_name}-aws-accounts"
    Environment = "production"
  }
}

# IAM Policy for accessing the DynamoDB table
# Following principle of least privilege
resource "aws_iam_policy" "dynamodb_user_table_access" {
  name        = "${var.app_name}-dynamodb-user-table-access"
  description = "Policy for accessing the ${var.app_name}-users DynamoDB table with least privilege"
  
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect = "Allow"
        Action = [
          "dynamodb:DescribeTable",
          "dynamodb:GetItem",
          "dynamodb:PutItem",
          "dynamodb:UpdateItem",
          "dynamodb:DeleteItem",
          "dynamodb:BatchGetItem",
          "dynamodb:Query",
          "dynamodb:Scan"
        ]
        Resource = [
          aws_dynamodb_table.zenmicro_users.arn,
          "${aws_dynamodb_table.zenmicro_users.arn}/index/*"  # Include access to indices
        ]
      }
    ]
  })
}

# IAM Policy for accessing the AWS accounts DynamoDB table
# Following principle of least privilege
resource "aws_iam_policy" "dynamodb_aws_accounts_table_access" {
  name        = "${var.app_name}-dynamodb-aws-accounts-table-access"
  description = "Policy for accessing the ${var.app_name}-aws-accounts DynamoDB table with least privilege"
  
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect = "Allow"
        Action = [
          "dynamodb:DescribeTable",
          "dynamodb:GetItem",
          "dynamodb:PutItem",
          "dynamodb:UpdateItem",
          "dynamodb:DeleteItem",
          "dynamodb:BatchGetItem",
          "dynamodb:Query",
          "dynamodb:Scan"
        ]
        Resource = [
          aws_dynamodb_table.zenmicro_aws_accounts.arn,
          "${aws_dynamodb_table.zenmicro_aws_accounts.arn}/index/*"  # Include access to indices
        ]
      }
    ]
  })
}

# Attach the user table policy to the Lambda execution role
# This allows the Lambda function to access the DynamoDB table
resource "aws_iam_role_policy_attachment" "lambda_dynamodb_policy_attachment" {
  role       = aws_iam_role.lambda_execution_role.name
  policy_arn = aws_iam_policy.dynamodb_user_table_access.arn
}

# Attach the AWS accounts table policy to the Lambda execution role
# This allows the Lambda function to access the AWS accounts DynamoDB table
resource "aws_iam_role_policy_attachment" "lambda_dynamodb_aws_accounts_policy_attachment" {
  role       = aws_iam_role.lambda_execution_role.name
  policy_arn = aws_iam_policy.dynamodb_aws_accounts_table_access.arn
}

# Attach the user table policy to the Bedrock user
# This allows the Bedrock user to access the DynamoDB table
resource "aws_iam_user_policy_attachment" "bedrock_dynamodb_policy_attachment" {
  user       = aws_iam_user.bedrock_user.name
  policy_arn = aws_iam_policy.dynamodb_user_table_access.arn
}

# Attach the AWS accounts table policy to the Bedrock user
# This allows the Bedrock user to access the AWS accounts DynamoDB table
resource "aws_iam_user_policy_attachment" "bedrock_dynamodb_aws_accounts_policy_attachment" {
  user       = aws_iam_user.bedrock_user.name
  policy_arn = aws_iam_policy.dynamodb_aws_accounts_table_access.arn
}

# Outputs
output "dynamodb_user_table_name" {
  value       = aws_dynamodb_table.zenmicro_users.name
  description = "Name of the DynamoDB user table"
}

output "dynamodb_user_table_arn" {
  value       = aws_dynamodb_table.zenmicro_users.arn
  description = "ARN of the DynamoDB user table"
}

output "dynamodb_aws_accounts_table_name" {
  value       = aws_dynamodb_table.zenmicro_aws_accounts.name
  description = "Name of the DynamoDB AWS accounts table"
}

output "dynamodb_aws_accounts_table_arn" {
  value       = aws_dynamodb_table.zenmicro_aws_accounts.arn
  description = "ARN of the DynamoDB AWS accounts table"
}
