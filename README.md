# GenAI Infrastructure Chatbot Terraform Configuration

This Terraform configuration deploys the `ghcr.io/zenmicro-tech/genai-infrastructure-chatbot-next:latest` Docker image to AWS App Runner and sets up the necessary IAM permissions to access Amazon Bedrock.

## Important: GitHub Container Registry Image Deployment 

**App Runner Limitation**: AWS App Runner only supports images from Amazon ECR or ECR Public - it does not directly support GitHub Container Registry (ghcr.io) images.

This configuration uses a two-step approach:
1. **Copy to Amazon ECR**: Use the provided PowerShell script to copy the image from GitHub Container Registry to Amazon ECR
2. **Deploy with App Runner**: The Terraform configuration then deploys the image from ECR using AWS App Runner

## Resources Created

- Amazon ECR Repository to store the copied image
- AWS App Runner service to host the container
- IAM Role with permissions to access the Anthropic Claude 3.5 Sonnet model
- Service roles for App Runner

## Prerequisites

- AWS CLI configured with appropriate credentials
- Docker installed locally (for the image copy process)
- Access to the GitHub Container Registry image

## Secure Handling of Sensitive Variables

This configuration uses Terraform variables for sensitive values like Auth0 credentials and API keys. To use this configuration:

1. Create a `terraform.tfvars` file with the following variables:
   ```
   auth0_client_id     = "your-auth0-client-id"
   auth0_client_secret = "your-auth0-client-secret"
   auth0_secret        = "your-auth0-secret"
   openai_api_key      = "your-openai-api-key"
   ```

2. Add `terraform.tfvars` to your `.gitignore` file to prevent committing sensitive values to version control:
   ```
   echo "terraform.tfvars" >> .gitignore
   ```

## Deployment Instructions

### Step 1: Initialize Terraform
```
terraform init
```

### Step 2: Create the ECR Repository
```
terraform apply -target=aws_ecr_repository.app
```

### Step 3: Copy the GitHub Container Registry image to ECR
Run the provided PowerShell script:
```
./copy-image-to-ecr.ps1
```

### Step 4: Deploy App Runner with the ECR image
```
terraform apply
```

### Step 5: Access the Application
Once deployed, you can access the application via the App Runner service URL in the outputs.

## IAM Permissions

The configuration creates an IAM role that grants the application permissions to:

- Access the `anthropic.claude-3-5-sonnet-20240620-v1:0` model in Amazon Bedrock
- Invoke models and list available models

## Configuration

You can customize the deployment by modifying the variables in `variables.tf` or by providing a `.tfvars` file.

## Outputs

- `app_url`: URL of the App Runner service
- `app_service_id`: ID of the App Runner service
- `app_service_arn`: ARN of the App Runner service
- `iam_role_arn`: ARN of the IAM role with Bedrock permissions
- `bedrock_policy_arn`: ARN of the Bedrock IAM policy
