variable "location" {
  description = "Azure region to deploy resources"
  type        = string
  default     = "eastus"
}

variable "app_name" {
  description = "Name of the application"
  type        = string
  default     = "genai-infrastructure-chatbot"
}

variable "container_image" {
  description = "Container image to deploy"
  type        = string
  default     = "ghcr.io/zenmicro-tech/genai-infrastructure-chatbot-next:sha-e29d4dc"
}

variable "container_port" {
  description = "Port the container listens on"
  type        = number
  default     = 3000
}

variable "cpu" {
  description = "CPU units for the container (1 = 1 vCPU)"
  type        = number
  default     = 1
}

variable "memory" {
  description = "Memory in GB for the container"
  type        = number
  default     = 2
}

variable "auto_deployments_enabled" {
  description = "Whether to automatically deploy new images when pushed to the repository"
  type        = bool
  default     = true
}

variable "registry_username" {
  description = "Container registry username"
  type        = string
}

variable "registry_password" {
  description = "Container registry password/token"
  type        = string
  sensitive   = true
}

variable "certificate_password" {
  description = "Password for the SSL/TLS certificate"
  type        = string
  sensitive   = true
  default     = ""  # Empty default, will need to be provided when using a certificate
}

variable "github_registry_server" {
  description = "GitHub Container Registry server URL"
  type        = string
  default     = "ghcr.io"
}

# Define variables for sensitive Auth0 credentials that will be passed in
variable "auth0_client_id" {
  description = "Auth0 Client ID"
  type        = string
  sensitive   = true
}

variable "auth0_client_secret" {
  description = "Auth0 Client Secret"
  type        = string
  sensitive   = true
}

variable "auth0_secret" {
  description = "Auth0 Secret"
  type        = string
  sensitive   = true
  default     = "a-long-secret-value-that-should-be-at-least-32-characters"
}

variable "openai_api_key" {
  description = "OpenAI API Key"
  type        = string
  sensitive   = true
  default     = "your-openai-api-key"
}

# Non-sensitive environment variables
variable "environment_variables" {
  description = "Environment variables for the container"
  type        = list(object({
    name  = string
    value = string
  }))
  default = [
    {
      name  = "AUTH0_BASE_URL"
      value = "https://app.zenmicro.tech"
    },
    {
      name  = "AUTH0_ISSUER_BASE_URL"
      value = "https://dev-efwzgaxh1vhku02k.us.auth0.com"
    },
    {
      name  = "AUTH0_AUDIENCE"
      value = "https://api.zenmicro.tech/"
    },
    {
      name  = "BEDROCK_MODEL_ID"
      value = "anthropic.claude-3-5-sonnet-20240620-v1:0"
    },
    {
      name  = "BEDROCK_AGENT_ID"
      value = "96JOHG7JPT"
    },
    {
      name  = "BEDROCK_AGENT_ALIAS_ID"
      value = "VOTF2VIEDL"
    },
    {
      name  = "AWS_REGION"
      value = "us-east-1"
    }
  ]
}
