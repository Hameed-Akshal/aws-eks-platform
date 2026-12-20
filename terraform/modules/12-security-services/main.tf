data "aws_caller_identity" "current" {}

resource "aws_s3_bucket" "config" {
  count         = var.enable_config && var.config_bucket_name == "" ? 1 : 0
  bucket        = "${data.aws_caller_identity.current.account_id}-${var.region}-aws-config"
  force_destroy = false
  tags          = merge(var.tags, { Owner = var.owner })
}

resource "aws_s3_bucket_public_access_block" "config" {
  count                   = length(aws_s3_bucket.config) > 0 ? 1 : 0
  bucket                  = aws_s3_bucket.config[0].id
  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

resource "aws_s3_bucket_versioning" "config" {
  count  = length(aws_s3_bucket.config) > 0 ? 1 : 0
  bucket = aws_s3_bucket.config[0].id
  versioning_configuration { status = "Enabled" }
}

resource "aws_s3_bucket_server_side_encryption_configuration" "config" {
  count  = length(aws_s3_bucket.config) > 0 ? 1 : 0
  bucket = aws_s3_bucket.config[0].id
  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm     = "aws:kms"
      kms_master_key_id = var.config_kms_key_arn
    }
  }

  lifecycle {
    precondition {
      condition     = var.config_kms_key_arn != ""
      error_message = "An existing customer-managed KMS key ARN is required for a module-managed AWS Config bucket."
    }
  }
}

resource "aws_s3_bucket_lifecycle_configuration" "config" {
  count  = length(aws_s3_bucket.config) > 0 ? 1 : 0
  bucket = aws_s3_bucket.config[0].id

  rule {
    id     = "abort-incomplete-uploads"
    status = "Enabled"
    abort_incomplete_multipart_upload {
      days_after_initiation = 7
    }
  }
}

resource "aws_iam_role" "config" {
  count = var.enable_config && var.config_role_arn == "" ? 1 : 0
  name  = "${data.aws_caller_identity.current.account_id}-${var.region}-aws-config"
  tags  = merge(var.tags, { Owner = var.owner })

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Principal = { Service = "config.amazonaws.com" }
      Action    = "sts:AssumeRole"
    }]
  })
}

resource "aws_iam_role_policy_attachment" "config" {
  count      = length(aws_iam_role.config) > 0 ? 1 : 0
  role       = aws_iam_role.config[0].name
  policy_arn = "arn:aws:iam::aws:policy/service-role/AWS_ConfigRole"
}

resource "aws_guardduty_detector" "this" {
  count = var.enable_guardduty ? 1 : 0

  enable                       = true
  finding_publishing_frequency = "FIFTEEN_MINUTES"
  tags                         = merge(var.tags, { Owner = var.owner })
}

resource "aws_securityhub_account" "this" {
  count = var.enable_securityhub ? 1 : 0
}

resource "aws_securityhub_standards_subscription" "aws_foundational" {
  count = var.enable_securityhub ? 1 : 0

  standards_arn = "arn:aws:securityhub:${var.region}::standards/aws-foundational-security-best-practices/v/1.0.0"

  depends_on = [aws_securityhub_account.this]
}

resource "aws_config_configuration_recorder" "this" {
  count = var.enable_config ? 1 : 0

  name     = "${data.aws_caller_identity.current.account_id}-${var.region}"
  role_arn = var.config_role_arn != "" ? var.config_role_arn : aws_iam_role.config[0].arn

  recording_group {
    all_supported                 = true
    include_global_resource_types = true
  }

  depends_on = [aws_iam_role_policy_attachment.config]
}

resource "aws_config_delivery_channel" "this" {
  count = var.enable_config ? 1 : 0

  name           = aws_config_configuration_recorder.this[0].name
  s3_bucket_name = var.config_bucket_name != "" ? var.config_bucket_name : aws_s3_bucket.config[0].bucket
  s3_kms_key_arn = var.config_kms_key_arn == "" ? null : var.config_kms_key_arn

  lifecycle {
    precondition {
      condition     = var.config_kms_key_arn == "" ? true : split(":", var.config_kms_key_arn)[3] == var.region
      error_message = "The AWS Config KMS key must be in the same region as the delivery channel."
    }
  }

  depends_on = [aws_config_configuration_recorder.this, aws_s3_bucket_server_side_encryption_configuration.config]
}

resource "aws_config_configuration_recorder_status" "this" {
  count = var.enable_config ? 1 : 0

  name       = aws_config_configuration_recorder.this[0].name
  is_enabled = true

  depends_on = [aws_config_delivery_channel.this]
}

resource "aws_config_conformance_pack" "baseline" {
  count = var.enable_config && var.enable_config_conformance_pack ? 1 : 0

  name = "${var.region}-platform-baseline"
  template_body = templatefile("${path.module}/conformance-pack.yaml.tftpl", {
    account_id = data.aws_caller_identity.current.account_id
  })

  depends_on = [aws_config_configuration_recorder_status.this]
}
