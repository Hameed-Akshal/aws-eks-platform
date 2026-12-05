variable "region" {
  description = "AWS region for regional security services."
  type        = string
}

variable "owner" {
  description = "Owner responsible for this repository's security-service configuration."
  type        = string
  default     = "admin"

  validation {
    condition     = trimspace(var.owner) != ""
    error_message = "owner must not be empty."
  }
}

variable "enable_guardduty" {
  description = "Enable GuardDuty in this account/region. Confirm central ownership first."
  type        = bool
  default     = false
}

variable "enable_securityhub" {
  description = "Enable Security Hub in this account/region. Confirm central ownership first."
  type        = bool
  default     = false
}

variable "enable_config" {
  description = "Enable AWS Config in this account/region. Confirm central ownership first."
  type        = bool
  default     = false
}

variable "enable_config_conformance_pack" {
  description = "Deploy the baseline AWS Config conformance pack after Config is healthy."
  type        = bool
  default     = false
}

variable "config_bucket_name" {
  description = "Optional existing S3 bucket for AWS Config snapshots and history. Empty creates one."
  type        = string
  default     = ""
}

variable "config_role_arn" {
  description = "Optional existing IAM role ARN assumed by AWS Config. Empty creates one."
  type        = string
  default     = ""
}

variable "tags" {
  description = "Tags applied to supported security-service resources."
  type        = map(string)
  default     = {}
}
