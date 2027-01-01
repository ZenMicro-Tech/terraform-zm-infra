### Azure Container Apps Configuration ###

locals {
  processed_environment_variables = concat([
    {
      name  = "AUTH0_BASE_URL"
      value = "https://${var.domain_prefix}.zenmicro.tech"
    },
    {
      name  = "AUTH0_ISSUER_BASE_URL"
      value = var.auth0_issuer_base_url
    },
    {
      name  = "AUTH0_AUDIENCE"
      value = var.auth0_audience
    },
    {
      name  = "BEDROCK_AGENT_ID"
      value = var.agentcore_enabled ? "" : aws_bedrockagent_agent.infrastructure_agent[0].id
    },
    {
      name  = "BEDROCK_AGENT_ALIAS_ID"
      value = var.bedrock_agent_alias_id
    },
    {
      name  = "AWS_REGION"
      value = var.aws_region_env
    },
    {
      name  = "NEXT_PUBLIC_CLOUDFORMATION_TEMPLATE_URL"
      value = "https://${aws_s3_bucket.cloudformation_templates.bucket}.s3.${var.aws_region_env}.amazonaws.com/${aws_s3_object.create_role_template.key}"
    },
    {
      name  = "NEXT_PUBLIC_PAYPAL_BASIC_PLAN_ID"
      value = var.paypal_basic_plan_id
    },
    {
      name  = "NEXT_PUBLIC_PAYPAL_BUSINESS_PLAN_ID"
      value = var.paypal_business_plan_id
    },
    {
      name  = "NEXT_PUBLIC_PAYPAL_PREMIUM_PLAN_ID"
      value = var.paypal_premium_plan_id
    },
    {
      name  = "NEXT_PUBLIC_PAYPAL_CLIENT_ID"
      value = var.paypal_client_id
    },
    {
      name  = "PAYPAL_CLIENT_ID"
      value = var.paypal_client_id
    },
    {
      name = "USER_TABLE"
      value = aws_dynamodb_table.zenmicro_users.arn
    },
    {
      name = "ACCOUNT_TABLE"
      value = aws_dynamodb_table.zenmicro_aws_accounts.arn
    },
    {
      name  = "LAMBDA_EXECUTION_ROLE_ARN"
      value = aws_iam_role.lambda_execution_role.arn
    },
    {
      name  = "AGENTCORE_RUNTIME_ARN"
      value = var.agentcore_enabled ? aws_bedrockagentcore_agent_runtime.zenMicro[0].agent_runtime_arn : ""
    },
    {
      name  = "NEXT_PUBLIC_GOOGLE_TAG_ID"
      value = var.next_public_google_tag_id
    }
  ], local.app_oidc_enabled ? [
    {
      name  = "AWS_APP_ROLE_ARN"
      value = aws_iam_role.app_role[0].arn
    },
    {
      name  = "AWS_OIDC_AUDIENCE"
      value = var.aws_oidc_audience
    },
    {
      name  = "AZURE_CLIENT_ID"
      value = azurerm_user_assigned_identity.app_identity.client_id
    }
  ] : [])
}

# Resource Group for Container Apps
resource "azurerm_resource_group" "rg" {
  name     = "${var.app_name}-rg"
  location = var.location
}

# Log Analytics Workspace for Container Apps
resource "azurerm_log_analytics_workspace" "workspace" {
  name                = "${var.app_name}-logs"
  location            = azurerm_resource_group.rg.location
  resource_group_name = azurerm_resource_group.rg.name
  sku                 = "PerGB2018"
  retention_in_days   = 30
}

# Container Apps Environment
resource "azurerm_container_app_environment" "env" {
  name                       = "${var.app_name}-env"
  location                   = azurerm_resource_group.rg.location
  resource_group_name        = azurerm_resource_group.rg.name
  log_analytics_workspace_id = azurerm_log_analytics_workspace.workspace.id
}

# User Assigned Managed Identity for Container App
resource "azurerm_user_assigned_identity" "app_identity" {
  name                = "${var.app_name}-identity"
  location            = azurerm_resource_group.rg.location
  resource_group_name = azurerm_resource_group.rg.name
}

# Container App
resource "azurerm_container_app" "app" {
  name                         = var.app_name
  container_app_environment_id = azurerm_container_app_environment.env.id
  resource_group_name          = azurerm_resource_group.rg.name
  revision_mode                = "Single"

  identity {
    type         = "UserAssigned"
    identity_ids = [azurerm_user_assigned_identity.app_identity.id]
  }

  template {
    container {
      name   = var.app_name
      # Using the container image from variables
      image  = var.container_image
     cpu    = 0.25
      memory = "0.5Gi"

      # Trigger a new replica creation when credentials change
      env {
        name  = "CREDENTIAL_ROTATION_TRIGGER"
        value = local.force_recreate_credentials
      }

      # AWS Credentials for Bedrock access
      env {
        name        = "AWS_ACCESS_KEY_ID"
        secret_name = "aws-access-key-id"
      }
      
      env {
        name        = "AWS_SECRET_ACCESS_KEY"
        secret_name = "aws-secret-access-key"
      }
      
      # Add Auth0 credentials as environment variables using secrets
      env {
        name        = "AUTH0_CLIENT_ID"
        secret_name = "auth0-client-id"
      }
      
      env {
        name        = "AUTH0_CLIENT_SECRET"
        secret_name = "auth0-client-secret"
      }
      
      env {
        name        = "AUTH0_SECRET"
        secret_name = "auth0-secret"
      }
      
      # Add PayPal credentials as environment variables using secrets
      env {
        name        = "PAYPAL_CLIENT_ID"
        secret_name = "paypal-client-id"
      }
      
      env {
        name        = "PAYPAL_SECRET"
        secret_name = "paypal-secret"
      }
      
      # Add non-sensitive environment variables
      dynamic "env" {
        for_each = local.processed_environment_variables
        content {
          name  = env.value.name
          value = env.value.value
        }
      }
    }

    min_replicas = var.min_replicas
    max_replicas = var.max_replicas
  }

  ingress {
    allow_insecure_connections = false
    external_enabled           = true
    target_port                = var.container_port
    
    traffic_weight {
      percentage      = 100
      latest_revision = true
    }
  }
  
  # GitHub Container Registry authentication using variables
  registry {
    server               = var.github_registry_server
    username             = var.registry_username
    password_secret_name = "registry-password"
  }
  
  secret {
    name  = "registry-password"
    value = var.registry_password
  }
  
  # Add AWS credentials as secrets
  secret {
    name  = "aws-access-key-id"
    value = aws_iam_access_key.bedrock_access_key.id
  }
  
  secret {
    name  = "aws-secret-access-key"
    value = aws_iam_access_key.bedrock_access_key.secret
  }
  
  # Add Auth0 credentials as secrets
  secret {
    name  = "auth0-client-id"
    value = var.auth0_client_id
  }
  
  secret {
    name  = "auth0-client-secret"
    value = var.auth0_client_secret
  }
  
  secret {
    name  = "auth0-secret"
    value = var.auth0_secret
  }
  
  # Add PayPal credentials as secrets
  secret {
    name  = "paypal-client-id"
    value = var.paypal_client_id
  }
  
  secret {
    name  = "paypal-secret"
    value = var.paypal_secret
  }
}

# Add variable for auto-pause
variable "enable_auto_pause" {
  description = "Whether to enable auto-pause functionality (scale to zero)"
  type        = bool
  default     = true
}

variable "auto_pause_idle_timeout" {
  description = "Number of minutes without traffic before pausing the service (5-24000 minutes)"
  type        = number
  default     = 60  # 1 hour of inactivity
}
