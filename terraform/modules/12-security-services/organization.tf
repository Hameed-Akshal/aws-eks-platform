variable "guardduty_delegated_admin_id" {
  description = "Only set in the single regional delegated administrator stack authorized to enroll new accounts."
  type        = string
  default     = null
}

resource "aws_guardduty_organization_configuration" "new_members" {
  count                            = var.enable_guardduty && var.guardduty_delegated_admin_id != null ? 1 : 0
  detector_id                      = aws_guardduty_detector.this[0].id
  auto_enable_organization_members = "NEW"

  lifecycle {
    precondition {
      condition     = var.guardduty_delegated_admin_id == data.aws_caller_identity.current.account_id
      error_message = "Run organization enrollment only from the designated GuardDuty administrator."
    }
  }
}
