# Datadog Log Lambda Forwarder for AWS

This Terraform module creates the Datadog Log Lambda Forwarder infrastructure in AWS, which pushes logs, metrics, and traces from AWS services to Datadog.

## Features

- **Lambda Function**: Main forwarder function that processes and forwards AWS observability data to Datadog
- **IAM Role**: Execution role with appropriate permissions for S3, KMS, Secrets Manager, and other AWS services
- **S3 Bucket**: Storage for failed events and caching, with encryption and lifecycle policies
- **Lambda Permissions**: For invocation by CloudWatch Logs, S3, SNS, and EventBridge
- **Secrets Management**: Support for storing Datadog API key in Secrets Manager or SSM Parameter Store
- **VPC Support**: Deploy forwarder in VPC with proxy
- **Scheduler**: For scheduled retry of stored failed events

## Usage

For complete usage examples demonstrating different configuration scenarios, see the [examples](https://github.com/DataDog/terraform-aws-log-lambda-forwarder-datadog/tree/main/examples) directory:

- **[Basic Example](https://github.com/DataDog/terraform-aws-log-lambda-forwarder-datadog/tree/main/examples/basic)** - Simple setup with minimal configuration, includes examples for API key storage using Secrets Manager or SSM Parameter Store
- **[VPC Example](https://github.com/DataDog/terraform-aws-log-lambda-forwarder-datadog/tree/main/examples/vpc)** - VPC deployment with enhanced metrics, custom log processing, and comprehensive tagging
- **[Multi-Region Example](https://github.com/DataDog/terraform-aws-log-lambda-forwarder-datadog/tree/main/examples/multi-region)** - Basic forwarder setup deployed across multiple AWS regions

### Extra Layers and Environment Variables

Use `additional_layers` and `additional_environment_variables` to customize the forwarder Lambda — for example, adding the [Datadog Lambda Extension](https://github.com/DataDog/datadog-lambda-extension) for forwarder telemetry:

```hcl
module "datadog_forwarder" {
  source = "DataDog/log-lambda-forwarder-datadog/aws"

  dd_api_key_secret_arn = aws_secretsmanager_secret.datadog_api_key.arn
  dd_site               = "datadoghq.com"

  additional_layers = [
    "arn:aws:lambda:us-east-1:464622532012:layer:Datadog-Extension-ARM:94"
  ]

  additional_environment_variables = {
    DD_TRACE_SAMPLING_RULES = jsonencode([{ sample_rate = 0.5 }])
  }
}
```

The extension reads the existing `DD_SITE` and `DD_API_KEY_SECRET_ARN` environment variables automatically. `additional_environment_variables` are merged last, so they take precedence over built-in variables on conflict.

## Requirements

| Name      | Version  |
| --------- | -------- |
| terraform | >= 1.9   |
| aws       | >= 6.21  |

## Providers

| Name | Version  |
| ---- | -------- |
| aws  | >= 6.21  |

## Inputs

### Required

| Name    | Description                                                                                                                                                                | Type     | Default           |
| ------- | -------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | -------- | ----------------- |
| dd_site | Datadog site to send data to. Options: `datadoghq.com`, `datadoghq.eu`, `us3.datadoghq.com`, `us5.datadoghq.com`, `ap1.datadoghq.com`, `ap2.datadoghq.com`, `uk1.datadoghq.com`, `ddog-gov.com`, `us2.ddog-gov.com` | `string` | `"datadoghq.com"` |

**Note**: You must provide **one** of the following for the Datadog API key:

- `dd_api_key` - The API key directly (will be stored in Secrets Manager)
- `dd_api_key_secret_arn` - ARN of existing Secrets Manager secret containing the API key
- `dd_api_key_ssm_parameter_name` - Name of SSM Parameter containing the API key
- `dd_org_uuid` - Datadog organization UUID to authenticate via Workload Identity Federation

### AWS Configuration

| Name   | Description                                                                                                                | Type     | Default |
| ------ | -------------------------------------------------------------------------------------------------------------------------- | -------- | ------- |
| region | AWS region to deploy the Datadog Forwarder to. If empty, the forwarder will be deployed to the region set by the provider. | `string` | `null`  |

### Lambda Configuration

| Name                  | Description                                                                                                                                                                       | Type          | Default              |
| --------------------- | --------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | ------------- | -------------------- |
| function_name         | Lambda function name                                                                                                                                                              | `string`      | `"DatadogForwarder"` |
| memory_size           | Memory size (128-10240 MB)                                                                                                                                                         | `number`      | `1024`               |
| timeout               | Timeout in seconds                                                                                                                                                                | `number`      | `120`                |
| reserved_concurrency  | Reserved concurrency                                                                                                                                                              | `string`      | `null`               |
| log_retention_in_days | CloudWatch log retention                                                                                                                                                          | `number`      | `90`                 |
| layer_version         | Version of the Datadog Forwarder Lambda layer                                                                                                                                     | `string`      | `"latest"`           |
| layer_arn             | Custom layer ARN (optional)                                                                                                                                                       | `string`      | `null`               |
| additional_layers     | Additional Lambda layers to attach to the forwarder function (e.g., [Datadog Lambda Extension](https://github.com/DataDog/datadog-lambda-extension))                              | `list(string)` | `[]`                |
| additional_environment_variables | Additional environment variables to set on the forwarder Lambda (e.g., `DD_TRACE_SAMPLING_RULES` for the [Datadog Lambda Extension](https://github.com/DataDog/datadog-lambda-extension)). Merged last, so these take precedence over built-in variables on conflict. | `map(string)`  | `{}`                |
| use_v6                | Deploy the v6 major version. Also changes `dd_store_failed_events`'s effective default from `false` to `true` (see below) — v6 provisions failed-event retry storage out of the box. | `bool`        | `false`              |
| zip_bucket            | Name of the S3 bucket holding the forwarder artifact. Defaults to the Datadog-published bucket for `region`. Internal only.                      | `string`      | `null`               |
| zip_version           | Version of the forwarder to deploy, or `latest` to track the most recent release.                                                                                                 | `string`      | `"latest"`           |
| fips                  | Use the FIPS 140-3 validated build of the forwarder. By default, it is enabled in the `aws-us-gov` partition and disabled in commercial. Commercial partition regions supported are us-east-1, us-east-2, us-west-1, and us-west-2. | `bool`        | `null`               |
| existing_iam_role_arn | ARN of existing IAM role to use for the Lambda function. When using an existing role, you must provide either `dd_api_key_secret_arn` or `dd_api_key_ssm_parameter_name`, and you are responsible for ensuring the role has the necessary permissions for any resources the module creates. See [Using an Existing IAM Role](#using-an-existing-iam-role) for details. | `string`      | `null`               |
| tags                  | Resource tags                                                                                                                                                                     | `map(string)` | `{}`                 |

### Datadog Configuration

| Name                          | Description                      | Type     | Default           |
| ----------------------------- | -------------------------------- | -------- | ----------------- |
| dd_api_key                    | Datadog API key                  | `string` | `null`            |
| dd_api_key_secret_arn         | ARN of secret storing API key    | `string` | `null`            |
| dd_api_key_ssm_parameter_name | SSM parameter name for API key   | `string` | `null`            |
| dd_org_uuid                   | Datadog organization UUID        | `string` | `null`            |
| dd_delegated_auth_refresh_interval_mins | Minutes between delegated-auth API key refreshes (only used with dd_org_uuid) | `number` | `null`            |
| dd_site                       | Datadog site                     | `string` | `"datadoghq.com"` |
| dd_tags                       | Custom tags for forwarded logs   | `string` | `null`            |
| dd_source                     | Custom source for forwarded logs | `string` | `null`            |
| dd_trace_enabled              | Enable trace forwarding          | `bool`   | `true`            |
| dd_enhanced_metrics           | Enable enhanced Lambda metrics   | `bool`   | `false`           |

### Tag Enrichment & Fetching

| Name                         | Description                                                                                                                                                   | Type   | Default |
| ---------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------- | ------ | ------- |
| dd_enrich_s3_tags            | Enrich logs from S3 with bucket tags via Datadog backend (requires Resource Collection enabled). Mutually exclusive with `dd_fetch_s3_tags`                   | `bool` | `null`  |
| dd_enrich_cloudwatch_tags    | Enrich logs from CloudWatch with log group tags via Datadog backend (requires Resource Collection enabled). Mutually exclusive with `dd_fetch_log_group_tags` | `bool` | `null`  |
| dd_fetch_lambda_tags         | Fetch Lambda tags                                                                                                                                             | `bool` | `null`  |
| dd_fetch_log_group_tags      | **(Deprecated in favor of dd_enrich_cloudwatch_tags)** Fetch Log Group tags                                                                                   | `bool` | `null`  |
| dd_fetch_s3_tags             | **(Deprecated in favor of dd_enrich_s3_tags)** Fetch S3 bucket tags                                                                                           | `bool` | `null`  |

### Log Processing

| Name                            | Description                         | Type     | Default |
| ------------------------------- | ----------------------------------- | -------- | ------- |
| dd_forward_log                  | Enable log forwarding               | `bool`   | `null`  |
| dd_step_functions_trace_enabled | Enable Step Functions tracing       | `bool`   | `null`  |
| dd_use_compression              | Enable log compression              | `bool`   | `null`  |
| redact_ip                       | Redact IP addresses                 | `bool`   | `null`  |
| redact_email                    | Redact email addresses              | `bool`   | `null`  |
| dd_scrubbing_rule               | Regex pattern for log scrubbing     | `string` | `null`  |
| dd_scrubbing_rule_replacement   | Replacement text for scrubbing      | `string` | `null`  |
| exclude_at_match                | Regex to exclude logs               | `string` | `null`  |
| include_at_match                | Regex to include only matching logs | `string` | `null`  |
| dd_multiline_log_regex_pattern  | Regex for multiline log detection   | `string` | `null`  |

### Network Configuration

| Name                   | Description                                                     | Type           | Default |
| ---------------------- | --------------------------------------------------------------- | -------------- | ------- |
| dd_use_vpc             | Deploy in VPC                                                   | `bool`         | `false` |
| vpc_security_group_ids | VPC Security Group IDs                                          | `list(string)` | `[]`    |
| vpc_subnet_ids         | VPC Subnet IDs                                                  | `list(string)` | `[]`    |
| dd_http_proxy_url      | List of url endpoints your proxy server exposes                 | `string`       | `null`  |
| dd_no_proxy            | List of domain names that should be excluded from the web proxy | `string`       | `null`  |
| dd_no_ssl              | Disable SSL                                                     | `string`       | `null`  |
| dd_url                 | Custom endpoint URL                                             | `string`       | `null`  |
| dd_port                | Custom endpoint port                                            | `string`       | `null`  |
| dd_skip_ssl_validation | Skip SSL validation                                             | `bool`         | `null`  |

### Advanced Configuration

| Name                              | Description                                              | Type     | Default |
| --------------------------------- | --------------------------------------------------------- | -------- | ------- |
| dd_compression_level              | Compression level (0-9)                                  | `string` | `null`  |
| dd_max_workers                    | Max concurrent workers                                   | `string` | `null`  |
| dd_log_level                      | Log level                                                | `string` | `null`  |
| dd_store_failed_events            | Store events that failed to reach Datadog (in S3, or in SQS when `dd_sqs_queue_url` is set). The `null` default resolves to `true` under `use_v6 = true` and `false` otherwise. | `bool`   | `null`  |
| dd_sqs_queue_url                  | SQS queue URL for failed event storage (v5 requires layer version >= 97; takes priority over S3 when set, auto-enables `dd_store_failed_events`) | `string` | `null`  |
| dd_schedule_retry_failed_events   | Periodically retry failed events (via AWS EventBridge)   | `bool`   | `null`  |
| dd_schedule_retry_interval        | Retry interval for scheduled forwarder invocation (via AWS EventBridge). Interpreted in hours pre-v6 and in minutes under v6. | `number` | `null`     |
| failed_events_retention_in_days   | Days to retain failed-event objects in the forwarder's S3 bucket before they expire | `number` | `30`    |
| async_max_retry_attempts          | Maximum Lambda asynchronous-invocation retry attempts (0-2) before an event is dropped or sent to `async_failure_destination` (v6 only) | `number` | `0`     |
| async_failure_destination         | ARN of the SQS queue, SNS topic, Lambda function, or EventBridge bus to receive events once asynchronous retries are exhausted (v6 only) | `string` | `null`  |
| dd_forwarder_bucket_name          | Custom S3 bucket name                                    | `string` | `null`  |
| dd_forwarder_existing_bucket_name | Existing S3 bucket name                                  | `string` | `null`  |
| dd_api_url                        | Custom API URL                                           | `string` | `null`  |
| dd_trace_intake_url               | Custom trace intake URL                                  | `string` | `null`  |
| additional_target_lambda_arns     | Additional Lambda ARNs to invoke                         | `string` | `null`  |
| log_group_kms_key_arn             | KMS key used to encrypt the Lambda's Cloudwatch log group (must be in the same region as the forwarder) | `string` | `null`  |

### IAM Configuration

| Name                                    | Description                            | Type           | Default |
| --------------------------------------- | -------------------------------------- | -------------- | ------- |
| iam_role_path                           | IAM role path                          | `string`       | `"/"`   |
| permissions_boundary_arn                | Permissions boundary ARN               | `string`       | `null`  |
| tags_cache_ttl_seconds                  | Tags cache TTL in seconds              | `number`       | `300`   |
| dd_allowed_kms_keys                     | Allow access to following KMS Key ARNs | `list(string)` | `["*"]` |
| dd_s3_log_bucket_arns                   | S3 ARN patterns the forwarder is allowed to read logs from. **Warning:** restricting this may break automatic log subscription and forwarder execution for buckets not in the list. See [Restricting S3 Log Read Access](#restricting-s3-log-read-access). | `list(string)` | `["*"]` |
| dd_forwarder_buckets_access_logs_target | Access logs target bucket              | `string`       | `null`  |

## Boolean Variable Behavior

For boolean variables with `null` defaults, three states are supported:

- `true` → Sets environment variable to `"true"`
- `false` → Sets environment variable to `"false"`
- `null` (unset) → Environment variable not set (uses forwarder defaults)

`dd_store_failed_events` is an exception: its `null` default resolves to `true` under
`use_v6 = true` (rather than leaving the environment variable unset), since v6 provisions
failed-event retry storage by default. It still resolves to `false` under `use_v6 = false`.

## Outputs

| Name                            | Description                             |
| ------------------------------- | --------------------------------------- |
| datadog_forwarder_arn           | Datadog Forwarder Lambda Function ARN   |
| datadog_forwarder_function_name | Datadog Forwarder Lambda Function Name  |
| datadog_forwarder_role_arn      | Forwarder IAM Role ARN                  |
| datadog_forwarder_role_name     | Forwarder IAM Role Name                 |
| dd_api_key_secret_arn           | Secrets Manager secret ARN (if created) |
| forwarder_bucket_name           | S3 bucket name (if created or existing) |
| forwarder_bucket_arn            | S3 bucket ARN (if created)              |
| forwarder_log_group_name        | CloudWatch Log Group name               |
| forwarder_log_group_arn         | CloudWatch Log Group ARN                |

## Setting up Log Forwarding

After deploying the forwarder, you need to configure your AWS services to send telemetry data to it.

### Recommended: Automatic Trigger Setup

The easiest way to set up log forwarding is using Datadog's automatic trigger configuration, configured on your AWS Account Integration in Datadog. Datadog automatically retrieves the log locations for the selected AWS services and adds them as triggers on the Datadog Forwarder Lambda function. Datadog also keeps the list up to date.

**[Datadog's Automatic Trigger Setup Guide](https://docs.datadoghq.com/logs/guide/send-aws-services-logs-with-the-datadog-lambda-function/?tab=awsconsole#automatically-set-up-triggers)**

This method automatically configures triggers for services like CloudWatch Log Groups, S3 buckets, and other AWS services without requiring manual Terraform configuration.

### Manual Trigger Setup

The [examples](https://github.com/DataDog/terraform-aws-log-lambda-forwarder-datadog/tree/main/examples) directory contains practical implementations of log subscription filters and event triggers. Common integration patterns include:

- **CloudWatch Log Groups**: Subscription filters to forward log streams
- **S3 Bucket Notifications**: Trigger forwarder when log files are uploaded
- **SNS Topics**: Forward CloudWatch alarms and other notifications
- **EventBridge Rules**: Forward custom application events

See the [basic](https://github.com/DataDog/terraform-aws-log-lambda-forwarder-datadog/tree/main/examples/basic) and [vpc](https://github.com/DataDog/terraform-aws-log-lambda-forwarder-datadog/tree/main/examples/vpc) examples for complete implementation details.

## IAM Permissions

The forwarder Lambda function is granted the following permissions:

- **S3**: Read access to all S3 objects for log processing (can be restricted with `dd_s3_log_bucket_arns`)
- **S3**: Read/write access to the forwarder bucket for caching and failed events
- **KMS**: Decrypt access for encrypted S3 buckets
- **KMS**: Encrypt/decrypt access for Cloudwatch log group key (if configured)
- **Secrets Manager**: Read access to the Datadog API key secret
- **SSM**: Read access to SSM parameters (if using SSM for API key)
- **Resource Groups**: Read access for tag fetching (if enabled)
- **CloudWatch Logs**: Read access for log group tags (if enabled)
- **VPC**: Network interface management (if VPC is enabled)
- **Lambda**: Invoke additional target functions (if configured)

### Encrypting the Forwarder's Log Group with a Customer Managed KMS Key

Setting `log_group_kms_key_arn` grants the forwarder's IAM role KMS permissions scoped via `kms:ViaService` to `logs.<region>.amazonaws.com`, but that alone is not sufficient. The key's own key policy must separately grant the CloudWatch Logs service principal for that region permission to use the key, or log group creation and log delivery will fail with an `AccessDeniedException`.

Add a statement like this to the KMS key's policy:

```json
{
  "Effect": "Allow",
  "Principal": {
    "Service": "logs.<region>.amazonaws.com"
  },
  "Action": [
    "kms:Encrypt",
    "kms:Decrypt",
    "kms:ReEncrypt*",
    "kms:GenerateDataKey*",
    "kms:Describe*"
  ],
  "Resource": "*",
  "Condition": {
    "ArnLike": {
      "kms:EncryptionContext:aws:logs:arn": "arn:aws:logs:<region>:<account-id>:log-group:/aws/lambda/<function-name>"
    }
  }
}
```

See [Encrypt log data in CloudWatch Logs using AWS KMS](https://docs.aws.amazon.com/AmazonCloudWatch/latest/logs/encrypt-log-data-kms.html) for details.

### Restricting S3 Log Read Access

By default, the forwarder IAM role grants `s3:GetObject` on all S3 buckets (`"*"`) so it can read logs from any bucket that triggers it. You can restrict this to specific buckets using `dd_s3_log_bucket_arns`:

```hcl
module "datadog_forwarder" {
  source = "path/to/this/module"

  dd_api_key = var.datadog_api_key
  dd_site    = "datadoghq.com"

  dd_s3_log_bucket_arns = [
    "arn:aws:s3:::my-log-bucket/*",
    "arn:aws:s3:::my-other-bucket/logs/*",
  ]
}
```

> **Warning:** Restricting `dd_s3_log_bucket_arns` may break [Datadog's automatic log subscription setup](#recommended-automatic-trigger-setup), since Datadog may subscribe the forwarder to S3 buckets that are not included in this list. It will also cause the forwarder to fail when processing logs from any bucket not covered by the provided ARN patterns. Only use this option if you manage your own triggers and know exactly which buckets will send logs to the forwarder.

### Using an Existing IAM Role

When using `existing_iam_role_arn`, you are responsible for ensuring your IAM role has the necessary permissions for all resources the module creates or uses:

- **API Key Access**: You must provide `dd_api_key_secret_arn`, `dd_api_key_ssm_parameter_name`, or `dd_org_uuid` (the module cannot grant your existing role access to a newly created secret; `dd_org_uuid` needs no secret access at all)
- **S3 Bucket**: If the module creates an S3 bucket (for tag caching with `dd_fetch_lambda_tags` or failed events with `dd_store_failed_events`), your role needs read/write access. Use the `forwarder_bucket_arn` output to configure your IAM policy.
- **CloudWatch Logs**: Your role needs permissions to write to CloudWatch Logs. Use the `forwarder_log_group_arn` output to configure your IAM policy. If the log group is encrypted with a KMS key, you will also need encrypt/decrypt permissions for that key.
- **Other Permissions**: Depending on your configuration, your role may need additional permissions (KMS decrypt, Resource Groups for tag fetching, VPC network interfaces, etc.)

This approach is useful when you want to apply least-privilege policies that are more restrictive than the module's default IAM role.

## Multi-Region Deployments

When deploying the forwarder across multiple AWS regions, you have two options:

### Option 1: Let the Module Create Resources (Recommended)

The simplest approach is to let the module create all resources in each region:

```hcl
provider "aws" {
  region = "us-east-1"
}

# us-east-1 deployment
module "datadog_forwarder_us_east_1" {
  source = "path/to/this/module"

  function_name = "DatadogForwarder"
  dd_api_key    = var.datadog_api_key
  dd_site       = "datadoghq.com"
}

# us-west-2 deployment
module "datadog_forwarder_us_west_2" {
  source = "path/to/this/module"
  region = "us-west-2"

  function_name = "DatadogForwarder"
  dd_api_key    = var.datadog_api_key
  dd_site       = "datadoghq.com"
}
```

The module automatically includes the region in IAM resource names to prevent global resource conflicts.

### Option 2: Bring Your Own IAM Role

If you want to use your own IAM role (e.g., for least-privilege policies), you can provide `existing_iam_role_arn` while letting the module create other resources:

```hcl
module "datadog_forwarder" {
  source = "path/to/this/module"

  function_name                     = "DatadogForwarder"
  existing_iam_role_arn             = "arn:aws:iam::123456789012:role/MyDatadogForwarderRole"
  dd_api_key_ssm_parameter_name     = "/datadog/api-key"  # Or use dd_api_key_secret_arn
  dd_site                           = "datadoghq.com"
}
```

Your IAM role must have permissions for resources the module creates. Use the module outputs (`forwarder_bucket_arn`, `forwarder_log_group_arn`) to configure your IAM policies. See [Using an Existing IAM Role](#using-an-existing-iam-role) for details.

### Option 3: Bring Your Own IAM Role, S3 Bucket, and Secret Reference

For advanced use cases where you want full control over all resources:

```hcl
module "datadog_forwarder" {
  source = "path/to/this/module"

  function_name                      = "DatadogForwarder"
  existing_iam_role_arn              = "arn:aws:iam::123456789012:role/DatadogForwarderRole"
  dd_forwarder_existing_bucket_name  = "my-datadog-bucket"
  dd_api_key_secret_arn              = "arn:aws:secretsmanager:us-east-1:123456789012:secret:datadog-api-key-abc123"
}
```

**Requirements when using `existing_iam_role_arn`:**

- Must specify `dd_api_key_secret_arn`, `dd_api_key_ssm_parameter_name`, or `dd_org_uuid` (the module cannot grant your existing role access to a newly created secret; `dd_org_uuid` needs no secret access at all)
- Your IAM role must have appropriate permissions for resources in each target region
- Secrets/parameters containing the Datadog API key should exist in each target region

## Scheduled retry

When you enable `dd_store_failed_events`, the Lambda forwarder stores any events that couldn’t be sent to Datadog in an S3 bucket or in an SQS queue. They aren’t automatically re‑processed on each Lambda invocation; instead, you must trigger a [manual Lambda run](https://docs.datadoghq.com/logs/guide/forwarder/?tab=manual) to process them again.

You can automate this re‑processing by enabling `dd_schedule_retry_failed_events` parameter, creating a scheduled Lambda invocation through [AWS EventBridge](https://docs.aws.amazon.com/lambda/latest/dg/with-eventbridge-scheduler.html). By default, the forwarder attempts re‑processing every six hours.

Keep in mind that log events can only be submitted with [timestamps up to 18 hours in the past](https://docs.datadoghq.com/logs/log_collection/?tab=host#custom-log-forwarding); older timestamps will cause the events to be discarded.

## Troubleshooting

### Common Issues

1. **Permission Denied Errors**: Ensure the Lambda has the required IAM permissions for your log sources
2. **VPC Connectivity**: When using VPC, ensure subnets have internet access or VPC endpoints configured
3. **API Key Issues**: Ensure the API key is valid and is associated with an org within the site specified by dd_site

### Debug Mode

Enable debug logging by setting `dd_log_level = "DEBUG"` in your module configuration.

### Monitoring

Monitor the forwarder using:

- CloudWatch Logs: `/aws/lambda/{function_name}`
- CloudWatch Metrics: Lambda function metrics

## License

This module is licensed under the Apache 2.0 License.

## References

- [Datadog Log Collection Documentation](https://docs.datadoghq.com/logs/log_collection/aws/)
- [Datadog Forwarder GitHub Repository](https://github.com/DataDog/datadog-serverless-functions/tree/master/aws/logs_monitoring)
