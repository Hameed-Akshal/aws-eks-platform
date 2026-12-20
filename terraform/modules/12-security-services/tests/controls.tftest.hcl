mock_provider "aws" {
  mock_data "aws_caller_identity" {
    defaults = { account_id = "123456789012" }
  }
}

variables {
  region           = "us-east-2"
  enable_guardduty = true
}

run "no_organization_changes_by_default" {
  command = plan
  assert {
    condition     = length(aws_guardduty_organization_configuration.new_members) == 0
    error_message = "A detector alone cannot opt into organization changes."
  }
}

run "wrong_admin" {
  command = plan
  variables {
    guardduty_delegated_admin_id = "111111111111"
  }
  expect_failures = [aws_guardduty_organization_configuration.new_members]
}

run "approved_controls" {
  command = plan
  variables {
    guardduty_delegated_admin_id = "123456789012"
    enable_config                = true
    config_kms_key_arn           = "arn:aws:kms:us-east-2:123456789012:key/11111111-2222-3333-4444-555555555555"
    config_bucket_controls = {
      config = {
        eventbridge       = true
        access_log_bucket = "mock-sink"
        replication = {
          destination_bucket                   = "mock-replica"
          destination_kms_key_arn              = "arn:aws:kms:us-west-2:123456789012:key/11111111-2222-3333-4444-555555555555"
          role_arn                             = "arn:aws:iam::123456789012:role/mock"
          versioning_and_permissions_confirmed = true
        }
      }
    }
  }
  override_data {
    target = data.aws_s3_bucket.replica
    values = { bucket_region = "us-west-2", arn = "arn:aws:s3:::mock-replica" }
  }
  override_data {
    target = data.aws_s3_bucket.log_sink
    values = { bucket_region = "us-east-2", id = "mock-sink" }
  }
  assert {
    condition = (aws_guardduty_organization_configuration.new_members[0].auto_enable_organization_members == "NEW" &&
      aws_s3_bucket_notification.events["config"].eventbridge &&
      aws_s3_bucket_logging.delivery["config"].target_bucket == "mock-sink" &&
    length(aws_s3_bucket_replication_configuration.replica) == 1)
    error_message = "Missing enabled controls."
  }
}
