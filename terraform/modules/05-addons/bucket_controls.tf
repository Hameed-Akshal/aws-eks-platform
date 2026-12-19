# Keys select existing managed buckets. Review destroys before removing a previously enabled control.
variable "velero_bucket_controls" {
  type = map(object({
    eventbridge = optional(bool, false)
    replication = optional(object({
      destination_bucket                   = string
      destination_kms_key_arn              = string
      role_arn                             = string
      versioning_and_permissions_confirmed = bool
    }))
    access_log_bucket = optional(string)
  }))
  default  = {}
  nullable = false
  validation {
    condition     = alltrue([for k in keys(var.velero_bucket_controls) : contains(["velero"], k)])
    error_message = "Unknown managed bucket name."
  }
}

locals {
  # AWS provider 6 exposes bucket_region separately from provider region.
  replica_regions = { for k, b in data.aws_s3_bucket.replica : k => try(b.bucket_region, b.region) }

  managed_buckets = {
    velero = one(aws_s3_bucket.velero[*].id)
  }
  active_controls = { for k, v in var.velero_bucket_controls : k => v if lookup(local.bucket_enabled, k, false) }
  bucket_enabled = {
    velero = length(aws_s3_bucket.velero) > 0
  }
}

# S3 has one notification configuration per bucket. Import existing rules first.
resource "aws_s3_bucket_notification" "events" {
  for_each    = { for k, v in local.active_controls : k => v if v.eventbridge }
  bucket      = local.managed_buckets[each.key]
  eventbridge = true
}

resource "aws_s3_bucket_replication_configuration" "replica" {
  for_each = { for k, v in local.active_controls : k => v.replication if v.replication != null }
  bucket   = local.managed_buckets[each.key]
  role     = each.value.role_arn

  rule {
    id     = "cross-region"
    status = "Enabled"
    filter { prefix = "" }
    delete_marker_replication { status = "Disabled" }
    source_selection_criteria {
      sse_kms_encrypted_objects { status = "Enabled" }
    }
    destination {
      bucket = data.aws_s3_bucket.replica[each.key].arn
      encryption_configuration {
        replica_kms_key_id = each.value.destination_kms_key_arn
      }
    }
  }

  lifecycle {
    precondition {
      condition = (
        each.value.versioning_and_permissions_confirmed &&
        each.value.destination_bucket != local.managed_buckets[each.key] &&
        local.replica_regions[each.key] != data.aws_region.velero[0].id &&
        can(regex("^arn:aws[a-z-]*:kms:${local.replica_regions[each.key]}:[0-9]{12}:key/[a-zA-Z0-9-]+$", each.value.destination_kms_key_arn)) &&
        can(regex("^arn:aws[a-z-]*:iam::${data.aws_caller_identity.current.account_id}:role/.+$", each.value.role_arn))
      )
      error_message = "Confirm versioning and permissions, source-account role and a different-region destination with its regional KMS key."
    }
  }

  depends_on = [aws_s3_bucket_versioning.velero]
}

data "aws_s3_bucket" "replica" {
  for_each = { for k, v in local.active_controls : k => v.replication if v.replication != null }
  bucket   = each.value.destination_bucket
}

data "aws_s3_bucket" "log_sink" {
  for_each = { for k, v in local.active_controls : k => v if v.access_log_bucket != null }
  bucket   = each.value.access_log_bucket
}

resource "aws_s3_bucket_logging" "delivery" {
  for_each      = data.aws_s3_bucket.log_sink
  bucket        = local.managed_buckets[each.key]
  target_bucket = each.value.id
  target_prefix = "s3-access/${local.managed_buckets[each.key]}/"

  lifecycle {
    precondition {
      condition     = each.value.id != local.managed_buckets[each.key] && try(each.value.bucket_region, each.value.region) == data.aws_region.velero[0].id
      error_message = "Use a separate same-region log sink with a scoped delivery policy."
    }
  }
}
