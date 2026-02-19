output "app_service_id" {
  description = "ID of the Azure Container App"
  value       = azurerm_container_app.app.id
}

output "custom_domain" {
  description = "Custom domain for the Container App"
  value       = azurerm_container_app_custom_domain.app_domain.name
}

output "resource_group_name" {
  description = "Resource Group name for Azure resources"
  value       = azurerm_resource_group.rg.name
}

# AWS IAM outputs for Bedrock access

output "aws_access_key_for_bedrock" {
  description = "AWS Access Key ID for Bedrock access"
  value       = aws_iam_access_key.bedrock_access_key.id
}

# MCP Server outputs

output "mcp_lambda_function_url" {
  description = "Lambda Function URL for MCP server (use with Claude Desktop)"
  value       = var.enable_mcp_server ? aws_lambda_function_url.mcp_function_url[0].function_url : null
}

output "mcp_lambda_arn" {
  description = "ARN of MCP Lambda function"
  value       = var.enable_mcp_server ? aws_lambda_function.mcp_function[0].arn : null
}

output "mcp_lambda_function_name" {
  description = "Name of MCP Lambda function"
  value       = var.enable_mcp_server ? aws_lambda_function.mcp_function[0].function_name : null
}