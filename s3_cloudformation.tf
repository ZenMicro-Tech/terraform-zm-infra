# S3 bucket to host CloudFormation templates publicly
resource "aws_s3_bucket" "cloudformation_templates" {
  bucket = "${var.app_name}-cloudformation-templates"

  tags = {
    Name = "${var.app_name}-cloudformation-templates"
    Purpose = "Public hosting of CloudFormation templates"
  }
}

# Enable versioning on the bucket
resource "aws_s3_bucket_versioning" "cloudformation_templates_versioning" {
  bucket = aws_s3_bucket.cloudformation_templates.id
  versioning_configuration {
    status = "Enabled"
  }
}

# Configure server-side encryption
resource "aws_s3_bucket_server_side_encryption_configuration" "cloudformation_templates_encryption" {
  bucket = aws_s3_bucket.cloudformation_templates.id

  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm = "AES256"
    }
  }
}

# Disable public access block to allow public read access
resource "aws_s3_bucket_public_access_block" "cloudformation_templates_pab" {
  bucket = aws_s3_bucket.cloudformation_templates.id

  block_public_acls       = false
  block_public_policy     = false
  ignore_public_acls      = false
  restrict_public_buckets = false
}

# Public read policy for the bucket
resource "aws_s3_bucket_policy" "cloudformation_templates_policy" {
  bucket = aws_s3_bucket.cloudformation_templates.id
  depends_on = [aws_s3_bucket_public_access_block.cloudformation_templates_pab]

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid       = "PublicReadGetObject"
        Effect    = "Allow"
        Principal = "*"
        Action    = "s3:GetObject"
        Resource  = "${aws_s3_bucket.cloudformation_templates.arn}/*"
      }
    ]
  })
}

# Upload the CloudFormation template
resource "aws_s3_object" "create_role_template" {
  bucket       = aws_s3_bucket.cloudformation_templates.id
  key          = "create-role.json"
  content_type = "application/json"
  
  # Use templatefile to substitute the Lambda role ARN
  content = templatefile("${path.module}/cloudformation/create-role.json", {
    lambda_role_arn = aws_iam_role.lambda_execution_role.arn
  })
  
  # Generate etag based on both template file and substituted content
  etag = md5(templatefile("${path.module}/cloudformation/create-role.json", {
    lambda_role_arn = aws_iam_role.lambda_execution_role.arn
  }))

  tags = {
    Name = "Customer Role Creation Template"
    Description = "CloudFormation template for creating customer IAM roles and S3 buckets"
  }
}

# Output the public URL of the CloudFormation template
output "cloudformation_template_url" {
  description = "Public URL of the CloudFormation template"
  value = "https://${aws_s3_bucket.cloudformation_templates.bucket}.s3.${var.aws_region_env}.amazonaws.com/${aws_s3_object.create_role_template.key}"
}

# Output the S3 bucket name
output "cloudformation_bucket_name" {
  description = "Name of the S3 bucket hosting CloudFormation templates"
  value = aws_s3_bucket.cloudformation_templates.id
}

# Output the S3 bucket ARN
output "cloudformation_bucket_arn" {
  description = "ARN of the S3 bucket hosting CloudFormation templates"
  value = aws_s3_bucket.cloudformation_templates.arn
}
