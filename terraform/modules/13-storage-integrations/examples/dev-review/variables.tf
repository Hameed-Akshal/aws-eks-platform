variable "source_region" {
  description = "Dev source region from its environment configuration."
  type        = string
}

variable "replication_region" {
  description = "Approved dev replication destination region from its environment configuration."
  type        = string
}

variable "pilot" {
  description = "One isolated dev pilot. Leave this unset to configure nothing. All names and approvals come from the dev account owner."
  type = object({
    account_id                             = string
    source_bucket                          = string
    access_log_bucket                      = string
    replica_bucket                         = string
    replica_kms_key_arn                    = string
    replication_role_arn                   = string
    source_and_target_versioning_confirmed = bool
    access_log_delivery_confirmed          = bool
    eventbridge_route_reviewed             = bool
  })
  default = null

  validation {
    condition = var.pilot == null ? true : (
      can(regex("^[0-9]{12}$", var.pilot.account_id)) &&
      length(toset([var.pilot.source_bucket, var.pilot.access_log_bucket, var.pilot.replica_bucket])) == 3 &&
      alltrue([for name in [var.pilot.source_bucket, var.pilot.access_log_bucket, var.pilot.replica_bucket] :
      can(regex("^pr6-dev-[a-z0-9][a-z0-9-]{0,54}$", name))]) &&
      var.pilot.source_and_target_versioning_confirmed &&
      var.pilot.access_log_delivery_confirmed &&
      var.pilot.eventbridge_route_reviewed
    )
    error_message = "Choose three distinct pr6-dev-* buckets and confirm versioning, access log permissions, and EventBridge routing."
  }
}
