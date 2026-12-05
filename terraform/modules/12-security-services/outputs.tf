output "guardduty_detector_id" {
  description = "GuardDuty detector ID when enabled."
  value       = try(aws_guardduty_detector.this[0].id, null)
}

output "securityhub_enabled" {
  description = "Whether Security Hub is enabled by this module."
  value       = var.enable_securityhub
}

output "config_recorder_name" {
  description = "AWS Config recorder name when enabled."
  value       = try(aws_config_configuration_recorder.this[0].name, null)
}
