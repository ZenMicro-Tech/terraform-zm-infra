### AWS Bedrock Agent Configuration ###

# Variable for Bedrock agent version
variable "bedrock_agent_version" {
  description = "Version of the Bedrock agent to use for routing configuration"
  type        = string
  default     = "DRAFT"
}

# IAM role for the Bedrock agent
resource "aws_iam_role" "bedrock_agent_role" {
  name = "${var.app_name}-bedrock-agent-role"
  force_detach_policies = true

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Action = "sts:AssumeRole"
        Effect = "Allow"
        Principal = {
          Service = "bedrock.amazonaws.com"
        }
      }
    ]
  })

  tags = {
    Name = "${var.app_name}-bedrock-agent-role"
  }
}

# IAM policy for Bedrock agent to invoke Lambda
resource "aws_iam_policy" "bedrock_agent_lambda_policy" {
  name        = "${var.app_name}-bedrock-agent-lambda-policy"
  description = "Policy to allow Bedrock agent to invoke Lambda function"
  
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Action = "lambda:InvokeFunction"
        Effect = "Allow"
        Resource = [
          aws_lambda_function.agent_action_function.arn,
          "${aws_lambda_function.agent_action_function.arn}:*"
        ]
      }
    ]
  })
}

# # Policy document for Bedrock agent model access
# data "aws_iam_policy_document" "bedrock_agent_model_policy_doc" {
#   statement {
#     actions = [
#       "bedrock:InvokeModel",
#       "bedrock:InvokeModelWithResponseStream",
#       "bedrock:RetrieveAndGenerate",
#       "bedrock:Converse",
#       "bedrock:GetInferenceProfile",
#       "bedrock:ListInferenceProfiles",
#       "bedrock:UseInferenceProfile"
#     ]
#     effect = "Allow"
#     resources = [
#       "arn:aws:bedrock:us-east-1::foundation-model/us.anthropic.claude-3-7-sonnet-20250219-v1:0",
#       "arn:aws:bedrock:us-east-1:317854062222:inference-profile/us.anthropic.claude-3-7-sonnet-20250219-v1:0",
#       "arn:aws:bedrock:us-east-1:*:knowledge-base/*",
#       "arn:aws:bedrock:us-east-1:*:agent-alias/*"
#     ]
#   }
# }



resource "aws_iam_role_policy_attachment" "bedrock_agent_fullaccess" {
  role       = aws_iam_role.bedrock_agent_role.name
  policy_arn = "arn:aws:iam::aws:policy/AmazonBedrockFullAccess"
}


# # Create a new attachment for the new policy
# resource "aws_iam_role_policy_attachment" "bedrock_agent_claude_attachment" {
#   role       = aws_iam_role.bedrock_agent_role.name
#   policy_arn = aws_iam_policy.bedrock_agent_claude_policy.arn
  
#   # Attach the new policy before trying to detach the old one
#   depends_on = [aws_iam_policy.bedrock_agent_claude_policy]
# }

# This uses a direct ARN string instead of a reference to the policy resource
# This way Terraform won't try to manage or delete the old policy
resource "aws_iam_role_policy_attachment" "bedrock_agent_model_attachment" {
  role       = aws_iam_role.bedrock_agent_role.name
  policy_arn = "arn:aws:iam::317854062222:policy/genai-infrastructure-chatbot-bedrock-agent-model-policy"
}

# Attach Lambda invocation policy to Bedrock agent role
resource "aws_iam_role_policy_attachment" "bedrock_agent_lambda_attachment" {
  role       = aws_iam_role.bedrock_agent_role.name
  policy_arn = aws_iam_policy.bedrock_agent_lambda_policy.arn
}

# Attach CloudWatch Logs policy to Bedrock agent role
resource "aws_iam_policy" "bedrock_agent_logs_policy" {
  name        = "${var.app_name}-bedrock-agent-logs-policy"
  description = "Policy to allow Bedrock agent to write to CloudWatch Logs"
  
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Action = [
          "logs:CreateLogGroup",
          "logs:CreateLogStream",
          "logs:PutLogEvents"
        ]
        Effect   = "Allow"
        Resource = "arn:aws:logs:*:*:*"
      }
    ]
  })
}

resource "aws_iam_role_policy_attachment" "bedrock_agent_logs_attachment" {
  role       = aws_iam_role.bedrock_agent_role.name
  policy_arn = aws_iam_policy.bedrock_agent_logs_policy.arn
}

# Use native Terraform resources for AWS Bedrock agent
resource "aws_bedrockagent_agent" "infrastructure_agent" {
  agent_name              = "${var.app_name}-agent"
  agent_resource_role_arn = aws_iam_role.bedrock_agent_role.arn
  foundation_model        = "us.anthropic.claude-3-7-sonnet-20250219-v1:0"
  description             = "An agent for infrastructure management and DevOps assistance"
  
  instruction = <<-EOT
You are the ZenMicro Infrastructure Assistant, an AI assistant specialized providing data and assistance for cloud infrastructure management.
Use and upbeat and friendly tone at all times.
Help users manage their cloud infrastructure, answer their questions to the best of your ability. 
When using the action group, extract relevant parameters from the user query and use them in the action group.

You have access to a tool with boto3 python SDK. When using this tool, be sure to ONLY use boto3 methods and parameters.

Here are some examples of how to use various AWS services:

1. Example for listing EC2 instances:
operation: "describe_instances"
service: "ec2"
region: "us-east-1"
account_id: "317854062222"

2. Example for getting S3 buckets:
operation: "list_buckets"
service: "s3"
region: "us-east-1"
account_id: "317854062222"

3. Example for analyzing costs with Cost Explorer:
operation: "get_cost_and_usage"
service: "ce"
region: "us-east-1"
account_id: "317854062222"
requestBody: "{\"TimePeriod\":{\"Start\":\"2024-04-01\",\"End\":\"2024-05-01\"},\"Granularity\":\"MONTHLY\",\"Metrics\":[\"UnblendedCost\"],\"GroupBy\":[{\"Type\":\"DIMENSION\",\"Key\":\"SERVICE\"}]}"

4. Example for checking CloudWatch metrics:
operation: "list_metrics"
service: "cloudwatch"
region: "us-east-1"
account_id: "317854062222"
requestBody: "{\"Namespace\":\"AWS/EC2\"}"

If the user does not provide an account ID, use account: 317854062222.
If the user does not provide a region, use region us-east-1.
If you get an error from the action group, examine the error and try to rerun the action group based on the feedback from the error.
If you are still having issues, provide the error message to the user.
  EOT

  depends_on = [
    aws_lambda_function.agent_action_function,
    aws_iam_role_policy_attachment.bedrock_agent_lambda_attachment,
    aws_iam_role_policy_attachment.bedrock_agent_model_attachment,
    aws_iam_role_policy_attachment.bedrock_agent_logs_attachment
  ]
}

resource "aws_bedrockagent_agent_action_group" "infrastructure_actions" {
  action_group_name = "InfrastructureActions"
  agent_id          = aws_bedrockagent_agent.infrastructure_agent.id
  agent_version     = "DRAFT"
  description       = "Actions for managing and querying infrastructure resources"
  
  action_group_executor {
    lambda = aws_lambda_function.agent_action_function.arn
  }
  
  api_schema {
    payload = jsonencode({
      "openapi" = "3.0.0",
      "info" = {
        "title" = "Infrastructure AI API",
        "version" = "1.0.0",
        "description" = "API for infrastructure management actions"
      },
      "paths" = {
        "/aws-service-query" = {
          "post" = {
            "summary" = "Execute AWS service operation",
            "description" = "Execute any AWS service operation using the AWS SDK in the specified account",
            "operationId" = "executeAwsOperation",
            "parameters" = [
              {
                "name" = "service",
                "in" = "query",
                "description" = "AWS boto3 service name (e.g. ec2, s3, iam)",
                "required" = true,
                "schema" = {
                  "type" = "string",
                  "enum" = [
                    "accessanalyzer", "account", "acm", "acm-pca", "amp", "amplify", "amplifybackend", "amplifyuibuilder", 
                    "apigateway", "apigatewaymanagementapi", "apigatewayv2", "appconfig", "appconfigdata", "appfabric", 
                    "appflow", "appintegrations", "application-autoscaling", "application-insights", "application-signals", 
                    "applicationcostprofiler", "appmesh", "apprunner", "appstream", "appsync", "apptest", "arc-zonal-shift", 
                    "artifact", "athena", "auditmanager", "autoscaling", "autoscaling-plans", "b2bi", "backup", "backup-gateway", 
                    "backupsearch", "batch", "bcm-data-exports", "bcm-pricing-calculator", "bedrock", "bedrock-agent", 
                    "bedrock-agent-runtime", "bedrock-data-automation", "bedrock-data-automation-runtime", "bedrock-runtime", 
                    "billing", "billingconductor", "braket", "budgets", "ce", "chatbot", "chime", "chime-sdk-identity", 
                    "chime-sdk-media-pipelines", "chime-sdk-meetings", "chime-sdk-messaging", "chime-sdk-voice", "cleanrooms", 
                    "cleanroomsml", "cloud9", "cloudcontrol", "clouddirectory", "cloudformation", "cloudfront", 
                    "cloudfront-keyvaluestore", "cloudhsm", "cloudhsmv2", "cloudsearch", "cloudsearchdomain", "cloudtrail", 
                    "cloudtrail-data", "cloudwatch", "codeartifact", "codebuild", "codecatalyst", "codecommit", "codeconnections", 
                    "codedeploy", "codeguru-reviewer", "codeguru-security", "codeguruprofiler", "codepipeline", 
                    "codestar-connections", "codestar-notifications", "cognito-identity", "cognito-idp", "cognito-sync", 
                    "comprehend", "comprehendmedical", "compute-optimizer", "config", "connect", "connect-contact-lens", 
                    "connectcampaigns", "connectcampaignsv2", "connectcases", "connectparticipant", "controlcatalog", 
                    "controltower", "cost-optimization-hub", "cur", "customer-profiles", "databrew", "dataexchange", 
                    "datapipeline", "datasync", "datazone", "dax", "deadline", "detective", "devicefarm", "devops-guru", 
                    "directconnect", "discovery", "dlm", "dms", "docdb", "docdb-elastic", "drs", "ds", "ds-data", "dsql", 
                    "dynamodb", "dynamodbstreams", "ebs", "ec2", "ec2-instance-connect", "ecr", "ecr-public", "ecs", "efs", 
                    "eks", "eks-auth", "elastic-inference", "elasticache", "elasticbeanstalk", "elastictranscoder", "elb", 
                    "elbv2", "emr", "emr-containers", "emr-serverless", "entityresolution", "es", "events", "evidently", 
                    "finspace", "finspace-data", "firehose", "fis", "fms", "forecast", "forecastquery", "frauddetector", 
                    "freetier", "fsx", "gamelift", "geo-maps", "geo-places", "geo-routes", "glacier", "globalaccelerator", 
                    "glue", "grafana", "greengrass", "greengrassv2", "groundstation", "guardduty", "health", "healthlake", 
                    "iam", "identitystore", "imagebuilder", "importexport", "inspector", "inspector-scan", "inspector2", 
                    "internetmonitor", "invoicing", "iot", "iot-data", "iot-jobs-data", "iot1click-devices", "iot1click-projects", 
                    "iotanalytics", "iotdeviceadvisor", "iotevents", "iotevents-data", "iottwinmaker", "iotwireless", "ivs", 
                    "ivs-realtime", "ivschat", "kafka", "kafkaconnect", "kendra", "kendra-ranking", "keyspaces", "kinesis", 
                    "kinesis-video-archived-media", "kinesis-video-media", "kinesis-video-signaling", "kinesis-video-webrtc-storage", 
                    "kinesisanalytics", "kinesisanalyticsv2", "kinesisvideo", "kms", "lakeformation", "lambda", "launch-wizard", 
                    "lex-models", "lex-runtime", "lexv2-models", "lexv2-runtime", "license-manager", 
                    "license-manager-linux-subscriptions", "license-manager-user-subscriptions", "lightsail", "location", 
                    "logs", "lookoutequipment", "lookoutmetrics", "lookoutvision", "m2", "machinelearning", "macie2", 
                    "mailmanager", "managedblockchain", "managedblockchain-query", "marketplace-agreement", "marketplace-catalog", 
                    "marketplace-deployment", "marketplace-entitlement", "marketplace-reporting", "marketplacecommerceanalytics", 
                    "mediaconnect", "mediaconvert", "medialive", "mediapackage", "mediapackage-vod", "mediapackagev2", 
                    "mediastore", "mediastore-data", "mediatailor", "medical-imaging", "memorydb", "meteringmarketplace", 
                    "mgh", "mgn", "migration-hub-refactor-spaces", "migrationhub-config", "migrationhuborchestrator", 
                    "migrationhubstrategy", "mq", "mturk", "mwaa", "neptune", "neptune-graph", "neptunedata", "network-firewall", 
                    "networkflowmonitor", "networkmanager", "networkmonitor", "notifications", "notificationscontacts", "oam", 
                    "observabilityadmin", "omics", "opensearch", "opensearchserverless", "opsworks", "opsworkscm", 
                    "organizations", "osis", "outposts", "panorama", "partnercentral-selling", "payment-cryptography", 
                    "payment-cryptography-data", "pca-connector-ad", "pca-connector-scep", "pcs", "personalize", 
                    "personalize-events", "personalize-runtime", "pi", "pinpoint", "pinpoint-email", "pinpoint-sms-voice", 
                    "pinpoint-sms-voice-v2", "pipes", "polly", "pricing", "privatenetworks", "proton", "qapps", "qbusiness", 
                    "qconnect", "qldb", "qldb-session", "quicksight", "ram", "rbin", "rds", "rds-data", "redshift", 
                    "redshift-data", "redshift-serverless", "rekognition", "repostspace", "resiliencehub", "resource-explorer-2", 
                    "resource-groups", "resourcegroupstaggingapi", "robomaker", "rolesanywhere", "route53", 
                    "route53-recovery-cluster", "route53-recovery-control-config", "route53-recovery-readiness", "route53domains", 
                    "route53profiles", "route53resolver", "rum", "s3", "s3control", "s3outposts", "s3tables", "sagemaker", 
                    "sagemaker-a2i-runtime", "sagemaker-edge", "sagemaker-featurestore-runtime", "sagemaker-geospatial", 
                    "sagemaker-metrics", "sagemaker-runtime", "savingsplans", "scheduler", "schemas", "sdb", "secretsmanager", 
                    "security-ir", "securityhub", "securitylake", "serverlessrepo", "service-quotas", "servicecatalog", 
                    "servicecatalog-appregistry", "servicediscovery", "ses", "sesv2", "shield", "signer", "simspaceweaver", 
                    "sms", "sms-voice", "snow-device-management", "snowball", "sns", "socialmessaging", "sqs", "ssm", 
                    "ssm-contacts", "ssm-incidents", "ssm-quicksetup", "ssm-sap", "sso", "sso-admin", "sso-oidc", "stepfunctions", 
                    "storagegateway", "sts", "supplychain", "support", "support-app", "swf", "synthetics", "taxsettings", 
                    "textract", "timestream-influxdb", "timestream-query", "timestream-write", "tnb", "transcribe", "transfer", 
                    "translate", "trustedadvisor", "verifiedpermissions", "voice-id", "vpc-lattice", "waf", "waf-regional", 
                    "wafv2", "wellarchitected", "wisdom", "workdocs", "workmail", "workmailmessageflow", "workspaces", 
                    "workspaces-thin-client", "workspaces-web", "xray"
                  ]
                }
              },
              {
                "name" = "operation",
                "in" = "query",
                "description" = "AWS boto3 service operation to execute (e.g. describe_instances, list_buckets)",
                "required" = true,
                "schema" = {
                  "type" = "string"
                }
              },
              {
                "name" = "region",
                "in" = "query",
                "description" = "AWS region to execute the operation in",
                "required" = false,
                "schema" = {
                  "type" = "string",
                  "default" = "us-east-1"
                }
              },
              {
                "name" = "account_id",
                "in" = "query",
                "description" = "AWS account ID to execute the operation in",
                "required" = false,
                "schema" = {
                  "type" = "string",
                  "default" = "317854062222"
                }
              }
            ],
            "requestBody": {
              "description": "Parameters for the AWS operation",
              "required": false,
              "content": {
                "application/json": {
                  "schema": {
                    "type": "object",
                    "properties": {
                      "params": {
                        "type": "object",
                        "description": "Parameters to pass to the AWS operation"
                      }
                    }
                  }
                }
              }
            },
            "responses" = {
              "200" = {
                "description" = "Successful AWS operation response",
                "content" = {
                  "application/json" = {
                    "schema" = {
                      "type" = "object",
                      "properties" = {
                        "statusCode" = {
                          "type" = "integer",
                          "description" = "HTTP status code",
                          "example" = 200
                        },
                        "body" = {
                          "type" = "object",
                          "properties" = {
                            "result" = {
                              "type" = "object",
                              "description" = "AWS operation result"
                            },
                            "service" = {
                              "type" = "string",
                              "description" = "AWS service that was called"
                            },
                            "operation" = {
                              "type" = "string",
                              "description" = "AWS operation that was executed"
                            },
                            "region" = {
                              "type" = "string",
                              "description" = "AWS region the operation was executed in"
                            },
                            "account_id" = {
                              "type" = "string",
                              "description" = "AWS account ID the operation was executed in"
                            }
                          }
                        }
                      }
                    }
                  }
                }
              },
              "400" = {
                "description" = "Invalid request parameters",
                "content" = {
                  "application/json" = {
                    "schema" = {
                      "type" = "object",
                      "properties" = {
                        "statusCode" = {
                          "type" = "integer",
                          "description" = "HTTP status code",
                          "example" = 400
                        },
                        "body" = {
                          "type" = "object",
                          "properties" = {
                            "errorType" = {
                              "type" = "string",
                              "description" = "Type of error",
                              "example" = "ValidationError"
                            },
                            "message" = {
                              "type" = "string",
                              "description" = "Error message"
                            },
                            "retryable" = {
                              "type" = "boolean",
                              "description" = "Whether the operation can be retried",
                              "example" = false
                            }
                          }
                        }
                      }
                    }
                  }
                }
              },
              "500" = {
                "description" = "AWS operation error",
                "content" = {
                  "application/json" = {
                    "schema" = {
                      "type" = "object",
                      "properties" = {
                        "statusCode" = {
                          "type" = "integer",
                          "description" = "HTTP status code",
                          "example" = 500
                        },
                        "body" = {
                          "type" = "object",
                          "properties" = {
                            "errorType" = {
                              "type" = "string",
                              "description" = "Type of exception that occurred",
                              "example" = "ClientError"
                            },
                            "message" = {
                              "type" = "string",
                              "description" = "Error message"
                            },
                            "service" = {
                              "type" = "string",
                              "description" = "AWS service that was called"
                            },
                            "region" = {
                              "type" = "string",
                              "description" = "AWS region the operation was executed in"
                            },
                            "operation" = {
                              "type" = "string",
                              "description" = "AWS operation that was executed"
                            },
                            "account_id" = {
                              "type" = "string",
                              "description" = "AWS account ID the operation was executed in"
                            },
                            "retryable" = {
                              "type" = "boolean",
                              "description" = "Whether the operation can be retried",
                              "example" = true
                            }
                          }
                        }
                      }
                    }
                  }
                }
              }
            }
          }
        }
      }
    })
  }
  
  lifecycle {
    create_before_destroy = true
  }
}

# Alias resource that references the prepared agent
resource "aws_bedrockagent_agent_alias" "production" {
  agent_id         = aws_bedrockagent_agent.infrastructure_agent.id
  agent_alias_name = "production"
  description      = "Production version of the infrastructure agent"

  # Make sure the alias is created after the agent version
  depends_on = [
    aws_bedrockagent_agent.infrastructure_agent
  ]
}

# Outputs
output "bedrock_agent_role_arn" {
  value = aws_iam_role.bedrock_agent_role.arn
}

output "lambda_function_arn" {
  value = aws_lambda_function.agent_action_function.arn
}

output "bedrock_agent_id" {
  value = aws_bedrockagent_agent.infrastructure_agent.id
}

output "bedrock_agent_alias_id" {
  value = aws_bedrockagent_agent_alias.production.id
}
