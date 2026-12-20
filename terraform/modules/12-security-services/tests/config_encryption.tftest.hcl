mock_provider "aws" {
  mock_data "aws_caller_identity" {
    defaults = {
      account_id = "123456789012"
    }
  }
}

variables {
  region = "us-east-2"
}

run "disabled_does_not_create_config_bucket" {
  command = plan

  assert {
    condition     = length(aws_s3_bucket.config) == 0 && length(aws_config_delivery_channel.this) == 0
    error_message = "Disabled AWS Config unexpectedly plans resources."
  }
}

run "external_bucket_without_key_remains_unmodified" {
  command = plan

  variables {
    enable_config      = true
    config_bucket_name = "externally-managed-config-bucket"
  }

  assert {
    condition     = length(aws_s3_bucket.config) == 0 && aws_config_delivery_channel.this[0].s3_kms_key_arn == null
    error_message = "External bucket configuration changed without a key."
  }
}

run "managed_bucket_without_key_stops" {
  command = plan

  variables {
    enable_config = true
  }

  expect_failures = [aws_s3_bucket_server_side_encryption_configuration.config]
}

run "managed_bucket_with_existing_key_uses_sse_kms" {
  command = plan

  variables {
    enable_config      = true
    config_kms_key_arn = "arn:aws:kms:us-east-2:123456789012:key/11111111-2222-3333-4444-555555555555"
  }

  assert {
    condition     = aws_config_delivery_channel.this[0].s3_kms_key_arn == var.config_kms_key_arn
    error_message = "Delivery channel does not use the existing key."
  }
}

run "wrong_region_key_stops" {
  command = plan

  variables {
    enable_config      = true
    config_kms_key_arn = "arn:aws:kms:us-west-2:123456789012:key/11111111-2222-3333-4444-555555555555"
  }

  expect_failures = [aws_config_delivery_channel.this]
}
