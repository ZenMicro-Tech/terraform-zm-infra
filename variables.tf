variable "location" {
  description = "Azure region to deploy resources"
  type        = string
  default     = "eastus"
}

variable "app_name" {
  description = "Name of the application"
  type        = string
}

variable "domain_prefix" {
  description = "Prefix for the domain name (e.g., 'app', 'app-dev')"
  type        = string
  default     = "app"
}

variable "container_image" {
  description = "Container image to deploy"
  type        = string
  default     = "ghcr.io/zenmicro-tech/genai-infrastructure-chatbot-next:sha-f2215bd"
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

variable "min_replicas" {
  description = "Minimum number of container replicas"
  type        = number
  default     = 0
}

variable "max_replicas" {
  description = "Maximum number of container replicas"
  type        = number
  default     = 5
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

variable "paypal_client_id" {
  description = "PayPal Client ID"
  type        = string
  sensitive   = true
}

variable "paypal_secret" {
  description = "PayPal Secret"
  type        = string
  sensitive   = true
}

# Non-sensitive environment variables

variable "auth0_issuer_base_url" {
  description = "Auth0 Issuer Base URL"
  type        = string
  # default     = "https://dev-efwzgaxh1vhku02k.us.auth0.com"
}

variable "auth0_audience" {
  description = "Auth0 Audience"
  type        = string
  #default     = "https://api.zenmicro.tech/"
}

variable "bedrock_agent_alias_id" {
  description = "Bedrock Agent Alias ID for container app environment"
  type        = string
  default     = "TSTALIASID"
}

variable "aws_region_env" {
  description = "AWS Region for environment configuration (e.g., Bedrock, Lambda)"
  type        = string
  default     = "us-east-1"
}

variable "paypal_basic_plan_id" {
  description = "PayPal Basic Plan ID"
  type        = string
}

variable "paypal_business_plan_id" {
  description = "PayPal Business Plan ID"
  type        = string
}

variable "paypal_premium_plan_id" {
  description = "PayPal Premium Plan ID"
  type        = string
}

variable "next_public_google_tag_id" {
  description = "Google Tag Manager/Analytics ID"
  type        = string
  default     = ""
}

variable "aws_oidc_audience" {
  description = "Audience of the Azure token the app exchanges for AWS credentials. Leave empty to use access keys only."
  type        = string
  default     = ""
}

variable "credential_rotation_trigger" {
  description = "Change this value to force recreation of AWS access credentials"
  type        = string
  default     = "2025-06-19-v1"
}

# MCP Server Configuration Variables

variable "enable_mcp_server" {
  description = "Enable MCP server deployment"
  type        = bool
  default     = true
}

variable "mcp_lambda_memory_size" {
  description = "Memory allocation for MCP Lambda in MB"
  type        = number
  default     = 512
}

variable "mcp_lambda_timeout" {
  description = "Timeout for MCP Lambda in seconds"
  type        = number
  default     = 900
}

variable "enable_mcp_api_gateway" {
  description = "Enable API Gateway v2 for MCP (if false, only Lambda Function URL)"
  type        = bool
  default     = false
}

# AgentCore Configuration Variables

variable "agentcore_enabled" {
  description = "Enable Bedrock AgentCore agent deployment"
  type        = bool
  default     = true
}

variable "agentcore_agent_name" {
  description = "Name of the AgentCore agent"
  type        = string
  default     = "zenMicro_Agent"
}

variable "agentcore_runtime_type" {
  description = "Runtime type for AgentCore (e.g., PYTHON_3_13)"
  type        = string
  default     = "PYTHON_3_13"
}
