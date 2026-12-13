mock_provider "aws" {
  mock_data "aws_caller_identity" {
    defaults = {
      account_id = "123456789012"
      arn        = "arn:aws:iam::123456789012:user/test"
      user_id    = "AIDATEST"
    }
  }

  mock_data "aws_region" {
    defaults = {
      region = "us-east-1"
    }
  }

  mock_data "aws_partition" {
    defaults = {
      partition  = "aws"
      dns_suffix = "amazonaws.com"
    }
  }
}

variables {
  dd_site                = "datadoghq.com"
  region                 = "us-east-1"
  dd_api_key_secret_arn  = "arn:aws:secretsmanager:us-east-1:123456789012:secret:my-dd-key-AbCdEf"
  use_v6                 = true
  dd_store_failed_events = false
}

override_data {
  target = data.http.forwarder_zip_versions[0]
  values = {
    response_body = "{\"latest\":{\"forwarder_version\":\"6.0.0-rc.1\",\"release_date\":\"2026-09-15\"}}"
  }
}

run "async_failure_destination_grants_matching_iam_permission" {
  command = plan

  variables {
    async_failure_destination = "arn:aws:sqs:us-east-1:123456789012:my-failure-queue"
  }

  assert {
    condition     = strcontains(module.iam[0].forwarder_policy_json, "sqs:SendMessage")
    error_message = "async_failure_destination must grant the matching IAM permission (sqs:SendMessage for an SQS ARN)"
  }

  assert {
    condition     = strcontains(module.iam[0].forwarder_policy_json, "arn:aws:sqs:us-east-1:123456789012:my-failure-queue")
    error_message = "The IAM policy must reference the configured destination ARN"
  }
}

run "async_failure_destination_s3_grants_putobject_and_listbucket" {
  command = plan

  variables {
    async_failure_destination = "arn:aws:s3:::my-failure-bucket"
  }

  assert {
    condition     = strcontains(module.iam[0].forwarder_policy_json, "s3:PutObject") && strcontains(module.iam[0].forwarder_policy_json, "arn:aws:s3:::my-failure-bucket/*")
    error_message = "An S3 async_failure_destination must grant s3:PutObject on the bucket's object prefix"
  }

  assert {
    condition     = strcontains(module.iam[0].forwarder_policy_json, "s3:ListBucket") && strcontains(module.iam[0].forwarder_policy_json, "arn:aws:s3:::my-failure-bucket\"")
    error_message = "An S3 async_failure_destination must grant s3:ListBucket on the bucket itself"
  }
}
