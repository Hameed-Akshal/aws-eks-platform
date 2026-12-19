mock_provider "aws" {
  mock_data "aws_caller_identity" {
    defaults = {
      account_id = "123456789012"
    }
  }

  mock_data "aws_s3_bucket" {
    defaults = {
      id            = "prepared-target"
      arn           = "arn:aws:s3:::prepared-target"
      bucket_region = "us-east-2"
    }
  }
}

run "omitted_inputs_manage_nothing" {
  command = plan

  assert {
    condition = (
      length(data.aws_caller_identity.source) == 0 &&
      length(data.aws_s3_bucket.logging_target) == 0 &&
      length(data.aws_s3_bucket.replication_target) == 0 &&
      length(aws_s3_bucket_notification.eventbridge) == 0 &&
      length(aws_s3_bucket_logging.access) == 0 &&
      length(aws_s3_bucket_replication_configuration.cross_region) == 0
    )
    error_message = "Omitted settings must not read or manage any resources."
  }
}

run "configured_controls_use_approved_destinations" {
  command = plan

  variables {
    sources = {
      source-events = {
        account_id  = "123456789012"
        region      = "us-east-1"
        eventbridge = true
      }
      source-logs = {
        account_id = "123456789012"
        region     = "us-east-2"
        access_logging = {
          target_bucket                        = "prepared-target"
          target_prefix                        = "source-logs/"
          delivery_policy_and_sse_s3_confirmed = true
        }
      }
      source-data = {
        account_id = "123456789012"
        region     = "us-east-1"
        replication = {
          destination_bucket                     = "prepared-target"
          destination_region                     = "us-east-2"
          destination_kms_key_arn                = "arn:aws:kms:us-east-2:123456789012:key/11111111-2222-3333-4444-555555555555"
          role_arn                               = "arn:aws:iam::123456789012:role/ApprovedS3Replication"
          prefix                                 = "approved/"
          source_and_target_versioning_confirmed = true
        }
      }
    }
  }

  assert {
    condition     = aws_s3_bucket_notification.eventbridge["source-events"].eventbridge
    error_message = "The selected source must publish events."
  }
  assert {
    condition     = aws_s3_bucket_logging.access["source-logs"].target_bucket == "prepared-target"
    error_message = "Logging must only target the approved bucket."
  }
  assert {
    condition     = aws_s3_bucket_replication_configuration.cross_region["source-data"].rule[0].destination[0].bucket == "arn:aws:s3:::prepared-target"
    error_message = "Replication must only target the approved bucket."
  }
}

run "incorrect_log_target_is_rejected" {
  command = plan

  variables {
    sources = {
      source-logs = {
        account_id = "123456789012"
        region     = "us-east-1"
        access_logging = {
          target_bucket                        = "prepared-target"
          target_prefix                        = "source-logs/"
          delivery_policy_and_sse_s3_confirmed = true
        }
      }
    }
  }

  expect_failures = [aws_s3_bucket_logging.access]
}

run "same_region_replica_is_rejected" {
  command = plan

  variables {
    sources = {
      source-data = {
        account_id = "123456789012"
        region     = "us-east-2"
        replication = {
          destination_bucket                     = "prepared-target"
          destination_region                     = "us-east-2"
          destination_kms_key_arn                = "arn:aws:kms:us-east-2:123456789012:key/11111111-2222-3333-4444-555555555555"
          role_arn                               = "arn:aws:iam::123456789012:role/ApprovedS3Replication"
          prefix                                 = "approved/"
          source_and_target_versioning_confirmed = true
        }
      }
    }
  }

  expect_failures = [aws_s3_bucket_replication_configuration.cross_region]
}

run "wrong_source_credentials_are_rejected" {
  command = plan

  variables {
    sources = {
      source-events = {
        account_id  = "234567890123"
        region      = "us-east-1"
        eventbridge = true
      }
    }
  }

  expect_failures = [aws_s3_bucket_notification.eventbridge]
}
