mock_provider "aws" {
  mock_data "aws_caller_identity" {
    defaults = { account_id = "123456789012" }
  }
}

run "disabled_by_default" {
  command = plan

  assert {
    condition     = local.pilot == null
    error_message = "The pilot must be disabled without input."
  }
}

run "approved_dev_inputs_plan" {
  command = plan

  variables {
    pilot = {
      account_id                             = "123456789012"
      source_bucket                          = "pr6-dev-source-example"
      access_log_bucket                      = "pr6-dev-logs-example"
      replica_bucket                         = "pr6-dev-replica-example"
      replica_region                         = "us-west-2"
      replica_kms_key_arn                    = "arn:aws:kms:us-west-2:123456789012:key/aaaaaaaa-bbbb-cccc-dddd-eeeeeeeeeeee"
      replication_role_arn                   = "arn:aws:iam::123456789012:role/pr6-dev-replication"
      source_and_target_versioning_confirmed = true
      access_log_delivery_confirmed          = true
      eventbridge_route_reviewed             = true
    }
  }

  override_data {
    target = module.pilot.data.aws_s3_bucket.logging_target["pr6-dev-source-example"]
    values = {
      id            = "pr6-dev-logs-example"
      bucket_region = "us-east-2"
    }
  }

  override_data {
    target = module.pilot.data.aws_s3_bucket.replication_target["pr6-dev-source-example"]
    values = {
      arn           = "arn:aws:s3:::pr6-dev-replica-example"
      bucket_region = "us-west-2"
    }
  }
}

run "unreviewed_event_path_is_rejected" {
  command = plan

  variables {
    pilot = {
      account_id                             = "123456789012"
      source_bucket                          = "pr6-dev-source-example"
      access_log_bucket                      = "pr6-dev-logs-example"
      replica_bucket                         = "pr6-dev-replica-example"
      replica_region                         = "us-west-2"
      replica_kms_key_arn                    = "arn:aws:kms:us-west-2:123456789012:key/aaaaaaaa-bbbb-cccc-dddd-eeeeeeeeeeee"
      replication_role_arn                   = "arn:aws:iam::123456789012:role/pr6-dev-replication"
      source_and_target_versioning_confirmed = true
      access_log_delivery_confirmed          = true
      eventbridge_route_reviewed             = false
    }
  }
  expect_failures = [var.pilot]
}
