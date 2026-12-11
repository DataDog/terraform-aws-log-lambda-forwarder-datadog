# IAM Role for the Forwarder Lambda
resource "aws_iam_role" "forwarder_role" {
  name = "${trimsuffix(format("%.${64 - length("-${var.region}-Role")}s", var.function_name), "-")}-${var.region}-Role"
  path = var.iam_role_path

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Action = "sts:AssumeRole"
        Effect = "Allow"
        Principal = {
          Service = "lambda.amazonaws.com"
        }
      }
    ]
  })

  permissions_boundary = var.permissions_boundary_arn != null ? var.permissions_boundary_arn : null

  tags = var.tags
}

# IAM Role Policy Attachments
resource "aws_iam_role_policy_attachment" "lambda_basic_execution" {
  role       = aws_iam_role.forwarder_role.name
  policy_arn = "arn:${var.partition}:iam::aws:policy/service-role/AWSLambdaBasicExecutionRole"
}

# Only a forwarder deployed in a VPC needs the network-interface permissions this policy grants.
resource "aws_iam_role_policy_attachment" "lambda_vpc_access" {
  count = var.dd_use_vpc ? 1 : 0

  role       = aws_iam_role.forwarder_role.name
  policy_arn = "arn:${var.partition}:iam::aws:policy/service-role/AWSLambdaVPCAccessExecutionRole"
}

# Existing VPC deployments keep their attachment under the new indexed address.
moved {
  from = aws_iam_role_policy_attachment.lambda_vpc_access
  to   = aws_iam_role_policy_attachment.lambda_vpc_access[0]
}

locals {
  async_failure_destination_service = var.async_failure_destination != null ? split(":", var.async_failure_destination)[2] : null
  async_failure_destination_actions = {
    sqs    = "sqs:SendMessage"
    sns    = "sns:Publish"
    lambda = "lambda:InvokeFunction"
    events = "events:PutEvents"
  }
}

# IAM Policy for the Forwarder
resource "aws_iam_role_policy" "forwarder_policy" {
  name = "${aws_iam_role.forwarder_role.name}Policy"
  role = aws_iam_role.forwarder_role.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = flatten([
      # S3 permissions for forwarder bucket
      var.s3_bucket_permissions ? [
        {
          Effect = "Allow"
          Action = [
            "s3:GetObject",
            "s3:PutObject",
            "s3:DeleteObject"
          ]
          Resource = var.forwarder_bucket_arn != null ? "${var.forwarder_bucket_arn}/*" : "arn:${var.partition}:s3:::${var.dd_forwarder_existing_bucket_name}/*"
        },
      ] : [],

      var.s3_bucket_permissions ? [
        {
          Effect   = "Allow"
          Action   = ["s3:ListBucket"]
          Resource = var.forwarder_bucket_arn != null ? var.forwarder_bucket_arn : "arn:${var.partition}:s3:::${var.dd_forwarder_existing_bucket_name}"
          Condition = {
            StringLike = {
              "s3:prefix" = [
                "failed_events/*",
                "cache/*"
              ]
            }
          }
        }
      ] : [],

      # SQS permissions for failed event storage queue
      var.sqs_queue_arn != null ? [
        {
          Effect = "Allow"
          Action = [
            "sqs:SendMessage",
            "sqs:ReceiveMessage",
            "sqs:DeleteMessage",
            "sqs:ChangeMessageVisibility"
          ]
          Resource = var.sqs_queue_arn
        }
      ] : [],

      # Async invocation failure destination permissions (SQS, SNS, Lambda, EventBridge)
      var.async_failure_destination != null && local.async_failure_destination_service != "s3" ? [
        {
          Effect   = "Allow"
          Action   = [local.async_failure_destination_actions[local.async_failure_destination_service]]
          Resource = var.async_failure_destination
        }
      ] : [],

      # Async invocation failure destination permissions (S3)
      var.async_failure_destination != null && local.async_failure_destination_service == "s3" ? [
        {
          Effect   = "Allow"
          Action   = ["s3:PutObject"]
          Resource = "${var.async_failure_destination}/*"
        },
        {
          Effect   = "Allow"
          Action   = ["s3:ListBucket"]
          Resource = var.async_failure_destination
        }
      ] : [],

      # S3 read access for logs
      [
        {
          Effect   = "Allow"
          Action   = ["s3:GetObject"]
          Resource = var.dd_s3_log_bucket_arns
        }
      ],

      # KMS permissions for encrypted S3 buckets
      [
        {
          Effect   = "Allow"
          Action   = ["kms:Decrypt"]
          Resource = var.dd_allowed_kms_keys
        }
      ],

      # KMS permissions for Cloudwatch log group
      var.log_group_kms_key_arn == null ? [] : [
        {
          Effect = "Allow"
          Action = [
            "kms:Encrypt",
            "kms:ReEncrypt*",
            "kms:Decrypt",
            "kms:GenerateDataKey",
            "kms:Describe*"
          ]
          Resource = var.log_group_kms_key_arn
          Condition = {
            StringEquals = {
              "kms:ViaService" = [
                "logs.${var.region}.amazonaws.com"
              ]
            }
          }
        }
      ],

      # Secrets Manager permissions
      var.dd_api_key_ssm_parameter_name == null && var.dd_api_key_secret_arn != null ? [
        {
          Effect   = "Allow"
          Action   = ["secretsmanager:GetSecretValue"]
          Resource = var.dd_api_key_secret_arn
        }
      ] : [],

      # SSM Parameter Store permissions
      var.dd_api_key_ssm_parameter_name != null ? [
        {
          Effect = "Allow"
          Action = [
            "ssm:GetParameter",
            "ssm:GetParameters",
            "ssm:GetParametersByPath"
          ]
          Resource = "arn:${var.partition}:ssm:${var.region}:${var.account_id}:parameter${var.dd_api_key_ssm_parameter_name}"
        }
      ] : [],

      # Tag fetching permissions (Lambda and S3)
      coalesce(var.dd_fetch_lambda_tags, false) || coalesce(var.dd_fetch_s3_tags, false) ? [
        {
          Effect   = "Allow"
          Action   = ["tag:GetResources"]
          Resource = "*"
        }
      ] : [],

      # Log Group tag permissions
      coalesce(var.dd_fetch_log_group_tags, false) ? [
        {
          Effect   = "Allow"
          Action   = ["logs:ListTagsForResource"]
          Resource = "*"
        }
      ] : [],

      # VPC permissions
      var.dd_use_vpc ? [
        {
          Effect = "Allow"
          Action = [
            "ec2:CreateNetworkInterface",
            "ec2:DescribeNetworkInterfaces",
            "ec2:DeleteNetworkInterface"
          ]
          Resource = "*"
        }
      ] : [],

      # Additional target Lambda permissions
      length(var.additional_target_lambda_arns) > 0 ? [
        {
          Effect   = "Allow"
          Action   = ["lambda:InvokeFunction"]
          Resource = var.additional_target_lambda_arns
        }
      ] : []
    ])
  })
}
