locals {
  events = { for name, s in var.sources : name => s if s.eventbridge }
  logs   = { for name, s in var.sources : name => s if s.access_logging != null }
  copies = { for name, s in var.sources : name => s if s.replication != null }
}

data "aws_caller_identity" "source" {
  for_each = merge(local.events, local.logs, local.copies)
}

data "aws_s3_bucket" "logging_target" {
  for_each = local.logs

  region = each.value.region
  bucket = each.value.access_logging.target_bucket
}

data "aws_s3_bucket" "replication_target" {
  for_each = local.copies

  region = each.value.replication.destination_region
  bucket = each.value.replication.destination_bucket
}

resource "aws_s3_bucket_notification" "eventbridge" {
  for_each = local.events

  region      = each.value.region
  bucket      = each.key
  eventbridge = true

  lifecycle {
    precondition {
      condition     = data.aws_caller_identity.source[each.key].account_id == each.value.account_id
      error_message = "The AWS credentials must belong to the declared source bucket account."
    }
  }
}

resource "aws_s3_bucket_logging" "access" {
  for_each = local.logs

  region                = each.value.region
  bucket                = each.key
  expected_bucket_owner = each.value.account_id
  target_bucket         = data.aws_s3_bucket.logging_target[each.key].id
  target_prefix         = each.value.access_logging.target_prefix

  lifecycle {
    precondition {
      condition = (
        data.aws_caller_identity.source[each.key].account_id == each.value.account_id &&
        each.key != each.value.access_logging.target_bucket &&
        each.value.region == data.aws_s3_bucket.logging_target[each.key].bucket_region &&
        try(length(each.value.access_logging.target_prefix) > 0 && endswith(each.value.access_logging.target_prefix, "/"), false) &&
        each.value.access_logging.delivery_policy_and_sse_s3_confirmed
      )
      error_message = "Use source-account credentials and a separate same-region SSE-S3 access-log bucket, a non-empty prefix ending in /, and confirm same-account ownership and the scoped delivery policy."
    }
  }
}

resource "aws_s3_bucket_replication_configuration" "cross_region" {
  for_each = local.copies

  region = each.value.region
  bucket = each.key
  role   = each.value.replication.role_arn

  rule {
    id     = "cross-region"
    status = "Enabled"

    filter {
      prefix = each.value.replication.prefix
    }

    delete_marker_replication {
      status = "Disabled"
    }

    source_selection_criteria {
      sse_kms_encrypted_objects {
        status = "Enabled"
      }
    }

    destination {
      bucket = data.aws_s3_bucket.replication_target[each.key].arn

      encryption_configuration {
        replica_kms_key_id = each.value.replication.destination_kms_key_arn
      }
    }
  }

  lifecycle {
    precondition {
      condition = (
        data.aws_caller_identity.source[each.key].account_id == each.value.account_id &&
        each.key != each.value.replication.destination_bucket &&
        each.value.region != each.value.replication.destination_region &&
        each.value.replication.destination_region == data.aws_s3_bucket.replication_target[each.key].bucket_region &&
        try(split(":", each.value.replication.destination_kms_key_arn)[3], "") == each.value.replication.destination_region &&
        can(regex("^arn:aws[a-z-]*:kms:[a-z0-9-]+:[0-9]{12}:key/[A-Za-z0-9-]+$", each.value.replication.destination_kms_key_arn)) &&
        can(regex("^arn:aws[a-z-]*:iam::[0-9]{12}:role/.+$", each.value.replication.role_arn)) &&
        try(split(":", each.value.replication.role_arn)[4], "") == each.value.account_id &&
        each.value.replication.prefix != null &&
        each.value.replication.source_and_target_versioning_confirmed
      )
      error_message = "Use source-account credentials and versioned, distinct source and destination buckets in different regions, a replica-region KMS key ARN, a source-account role ARN, and an explicit prefix (empty means all objects)."
    }
  }
}
