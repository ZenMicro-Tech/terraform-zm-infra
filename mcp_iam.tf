### IAM Configuration for MCP Lambda ###
# Note: MCP Lambda shares the same execution role as the existing Bedrock Lambda
# This simplifies management and reduces IAM role duplication
# The lambda_execution_role already has all required permissions (ReadOnlyAccess, CloudWatch Logs, DynamoDB)
# for both Lambdas to function properly.
