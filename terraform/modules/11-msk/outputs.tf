output "cluster_arn" {
  description = "ARN of the MSK cluster."
  value       = aws_msk_cluster.this.arn
}

output "cluster_name" {
  description = "Name of the MSK cluster."
  value       = aws_msk_cluster.this.cluster_name
}

output "bootstrap_brokers_sasl_scram" {
  description = "TLS/SCRAM bootstrap broker endpoints."
  value       = aws_msk_cluster.this.bootstrap_brokers_sasl_scram
}

output "security_group_id" {
  description = "Security group attached to MSK brokers."
  value       = aws_security_group.brokers.id
}

output "secret_arn" {
  description = "Secrets Manager ARN containing the SCRAM credentials."
  value       = aws_secretsmanager_secret.scram.arn
}

output "log_group_name" {
  description = "CloudWatch log group for MSK broker logs."
  value       = aws_cloudwatch_log_group.msk.name
}
