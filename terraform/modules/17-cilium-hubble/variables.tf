variable "environment" {
  type = string
  validation {
    condition     = contains(["dev", "stage", "prod"], var.environment)
    error_message = "Unknown environment."
  }
}
variable "platform_cluster" {
  type = string
}
variable "region" {
  type = string
}
variable "account_id" {
  type = string
  validation {
    condition     = can(regex("^[0-9]{12}$", var.account_id))
    error_message = "Supply the expected AWS account ID."
  }
}
variable "mode" {
  type    = string
  default = "off"
  validation {
    condition     = contains(["off", "cilium", "hubble"], var.mode)
    error_message = "Use off, cilium or hubble."
  }
}
variable "enable_ui" {
  type    = bool
  default = false
}
