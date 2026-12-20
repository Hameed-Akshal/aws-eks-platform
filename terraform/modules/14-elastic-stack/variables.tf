variable "logging_backend" {
  type     = string
  default  = "none"
  nullable = false
  validation {
    condition     = contains(["none", "loki", "elastic", "both"], var.logging_backend)
    error_message = "Use none, loki, elastic or both."
  }
}

variable "enable_logstash" {
  type    = bool
  default = false
}

variable "manage_operator" {
  description = "Set false when a compatible cluster-wide ECK operator already exists."
  type        = bool
  default     = true
}

variable "node_count" {
  type    = number
  default = 3
  validation {
    condition     = var.node_count >= 1 && floor(var.node_count) == var.node_count
    error_message = "Specify a positive whole number of Elasticsearch nodes."
  }
}

variable "volume_gib" {
  type    = number
  default = 50
  validation {
    condition     = var.volume_gib >= 1 && floor(var.volume_gib) == var.volume_gib
    error_message = "Specify a positive whole disk size in GiB."
  }
}

variable "storage_class" {
  description = "Existing encrypted StorageClass. Empty creates a dedicated encrypted gp3 class."
  type        = string
  default     = ""
}

variable "retention_days" {
  type    = number
  default = 14
  validation {
    condition     = var.retention_days >= 1 && floor(var.retention_days) == var.retention_days
    error_message = "Retention must be a positive whole number of days."
  }
}

variable "snapshot" {
  description = "Optional dedicated S3 repository and scoped IRSA role for elastic-logs/platform-snapshots."
  type        = object({ bucket = string, region = string, role_arn = string, prefix = string })
  default     = null
  validation {
    condition = var.snapshot == null ? true : (
      can(regex("^arn:aws[a-z-]*:iam::[0-9]{12}:role/.+$", var.snapshot.role_arn)) &&
      can(regex("^[a-z0-9][a-z0-9.-]{1,61}[a-z0-9]$", var.snapshot.bucket)) &&
      can(regex("^[a-z0-9-]+$", var.snapshot.region)) &&
      can(regex("^[A-Za-z0-9_/-]+$", var.snapshot.prefix))
    )
    error_message = "Provide the repository bucket, unique prefix, region and IRSA role ARN."
  }
}

variable "monitor" {
  description = "Deploy a read-only Elasticsearch exporter and ServiceMonitor."
  type        = bool
  default     = false
}
