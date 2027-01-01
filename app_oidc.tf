### AWS access for the Container App without stored keys ###

# The app exchanges a token from its Azure managed identity for temporary AWS credentials.
# The AWS identity provider for the Azure tenant is shared by every environment, so it is created outside this module.

locals {
  app_oidc_enabled = var.aws_oidc_audience != ""
  app_oidc_issuer  = "sts.windows.net/${azurerm_user_assigned_identity.app_identity.tenant_id}/"
}

resource "aws_iam_role" "app_role" {
  count = local.app_oidc_enabled ? 1 : 0
  name  = "${var.app_name}-app-role"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Action = "sts:AssumeRoleWithWebIdentity"
        Effect = "Allow"
        Principal = {
          Federated = "arn:aws:iam::${data.aws_caller_identity.current.account_id}:oidc-provider/${local.app_oidc_issuer}"
        }
        Condition = {
          StringEquals = {
            "${local.app_oidc_issuer}:aud" = var.aws_oidc_audience
            "${local.app_oidc_issuer}:sub" = azurerm_user_assigned_identity.app_identity.principal_id
          }
        }
      }
    ]
  })

  tags = {
    Name = "${var.app_name}-app-role"
  }
}

# Same permissions as the Bedrock user
resource "aws_iam_role_policy" "app_bedrock_access" {
  count  = local.app_oidc_enabled ? 1 : 0
  name   = "${var.app_name}-bedrock-access"
  role   = aws_iam_role.app_role[0].id
  policy = aws_iam_user_policy.bedrock_direct_access.policy
}

resource "aws_iam_role_policy" "app_lambda_policy_management" {
  count  = local.app_oidc_enabled ? 1 : 0
  name   = "${var.app_name}-lambda-policy-management"
  role   = aws_iam_role.app_role[0].id
  policy = aws_iam_user_policy.lambda_policy_management.policy
}

resource "aws_iam_role_policy" "app_assume_lambda_role" {
  count  = local.app_oidc_enabled ? 1 : 0
  name   = "${var.app_name}-assume-lambda-role"
  role   = aws_iam_role.app_role[0].id
  policy = aws_iam_user_policy.assume_lambda_role_policy.policy
}

resource "aws_iam_role_policy_attachment" "app_dynamodb_users" {
  count      = local.app_oidc_enabled ? 1 : 0
  role       = aws_iam_role.app_role[0].name
  policy_arn = aws_iam_policy.dynamodb_user_table_access.arn
}

resource "aws_iam_role_policy_attachment" "app_dynamodb_aws_accounts" {
  count      = local.app_oidc_enabled ? 1 : 0
  role       = aws_iam_role.app_role[0].name
  policy_arn = aws_iam_policy.dynamodb_aws_accounts_table_access.arn
}
