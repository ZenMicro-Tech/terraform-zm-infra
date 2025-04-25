### Azure Container Apps Configuration ###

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
      
      # Add non-sensitive environment variables
      dynamic "env" {
        for_each = var.environment_variables
        content {
          name  = env.value.name
          value = env.value.value
        }
      }
    }

    min_replicas = 0
    max_replicas = 5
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
