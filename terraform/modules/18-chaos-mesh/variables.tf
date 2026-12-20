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
    condition     = contains(["off", "baseline", "ready"], var.mode)
    error_message = "Use off, baseline or ready."
  }
}
variable "pages" {
  type = object({ green = string, red = string, yellow = string })
}
