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