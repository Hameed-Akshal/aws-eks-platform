variable "sources" {
  description = "Explicit opt-ins for existing S3 buckets. Empty means no reads or writes."
  type = map(object({
    region      = string
    account_id  = string
    eventbridge = optional(bool, false)
    access_logging = optional(object({
      target_bucket                        = string
      target_prefix                        = string
      delivery_policy_and_sse_s3_confirmed = bool
    }))
    replication = optional(object({
      destination_bucket                     = string
      destination_region                     = string
      destination_kms_key_arn                = string
      role_arn                               = string
      prefix                                 = string
      source_and_target_versioning_confirmed = bool
    }))
  }))
  default  = {}
  nullable = false

  validation {
    condition = alltrue([
      for name, source in var.sources :
      can(regex("^[a-z0-9][a-z0-9.-]{1,61}[a-z0-9]$", name)) &&
      can(regex("^[a-z][a-z0-9-]+-[0-9]+$", source.region)) &&
      can(regex("^[0-9]{12}$", source.account_id))
    ])
    error_message = "Each source must identify a general-purpose S3 bucket, AWS region and 12-digit account."
  }
}
