variable "scram_rotation_lambda_arn" {
  description = "Existing tested MSK rotation Lambda with Secrets Manager invoke permission and client refresh configured."
  type        = string
  default     = null
}

data "aws_region" "rotation" {
  count = var.scram_rotation_lambda_arn == null ? 0 : 1
}

resource "aws_secretsmanager_secret_rotation" "scram" {
  count               = var.scram_rotation_lambda_arn == null ? 0 : 1
  secret_id           = aws_secretsmanager_secret.scram.id
  rotation_lambda_arn = var.scram_rotation_lambda_arn
  rotate_immediately  = false
  rotation_rules {
    automatically_after_days = 30
  }
  lifecycle {
    precondition {
      condition     = can(regex("^arn:aws[a-z-]*:lambda:${data.aws_region.rotation[0].id}:${data.aws_caller_identity.current.account_id}:function:[a-zA-Z0-9_-]+$", var.scram_rotation_lambda_arn))
      error_message = "Use a rotation function in the secret's account and region."
    }
  }
  depends_on = [aws_msk_scram_secret_association.this]
}
