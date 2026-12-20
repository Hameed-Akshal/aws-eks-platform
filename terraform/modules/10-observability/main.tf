data "aws_caller_identity" "current" {}

locals {
  keep_loki_storage = var.enable_loki || var.retain_loki_storage
  loki_bucket       = "${var.cluster_name}-loki-${data.aws_caller_identity.current.account_id}"
  tempo_bucket      = "${var.cluster_name}-tempo-${data.aws_caller_identity.current.account_id}"
}

resource "aws_kms_key" "loki" {
  count                   = local.keep_loki_storage ? 1 : 0
  description             = "KMS key for ${local.loki_bucket}"
  enable_key_rotation     = true
  deletion_window_in_days = 30
  tags                    = var.tags
}

resource "aws_kms_key" "tempo" {
  count                   = var.enable_tempo ? 1 : 0
  description             = "KMS key for ${local.tempo_bucket}"
  enable_key_rotation     = true
  deletion_window_in_days = 30
  tags                    = var.tags
}

data "aws_caller_identity" "kms" {}

resource "aws_kms_key_policy" "loki" {
  count  = local.keep_loki_storage ? 1 : 0
  key_id = aws_kms_key.loki[0].id
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Sid       = "EnableAccountAdministration"
      Effect    = "Allow"
      Principal = { AWS = "arn:aws:iam::${data.aws_caller_identity.kms.account_id}:root" }
      Action    = "kms:*"
      Resource  = "*"
    }]
  })
}

resource "aws_kms_key_policy" "tempo" {
  count  = var.enable_tempo ? 1 : 0
  key_id = aws_kms_key.tempo[0].id
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Sid       = "EnableAccountAdministration"
      Effect    = "Allow"
      Principal = { AWS = "arn:aws:iam::${data.aws_caller_identity.kms.account_id}:root" }
      Action    = "kms:*"
      Resource  = "*"
    }]
  })
}

###############################################################################
# Loki (logs) — S3 backed, Pod Identity for bucket access
###############################################################################
resource "aws_s3_bucket" "loki" {
  count         = local.keep_loki_storage ? 1 : 0
  bucket        = local.loki_bucket
  force_destroy = var.storage_force_destroy
  tags          = var.tags
}

resource "aws_s3_bucket" "access_logs" {
  count         = var.storage_access_logging_enabled && (local.keep_loki_storage || var.enable_tempo) ? 1 : 0
  bucket        = "${var.cluster_name}-s3-access-logs-${data.aws_caller_identity.current.account_id}"
  force_destroy = var.storage_force_destroy
  tags          = var.tags
}

resource "aws_kms_key" "access_logs" {
  count                   = var.storage_access_logging_enabled && (local.keep_loki_storage || var.enable_tempo) ? 1 : 0
  description             = "KMS key for ${var.cluster_name} S3 access logs"
  enable_key_rotation     = true
  deletion_window_in_days = 30
  tags                    = var.tags
}

resource "aws_kms_key_policy" "access_logs" {
  count  = var.storage_access_logging_enabled && (local.keep_loki_storage || var.enable_tempo) ? 1 : 0
  key_id = aws_kms_key.access_logs[0].id
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Sid       = "EnableAccountAdministration"
      Effect    = "Allow"
      Principal = { AWS = "arn:aws:iam::${data.aws_caller_identity.kms.account_id}:root" }
      Action    = "kms:*"
      Resource  = "*"
    }]
  })
}

resource "aws_s3_bucket_public_access_block" "access_logs" {
  count                   = var.storage_access_logging_enabled && (local.keep_loki_storage || var.enable_tempo) ? 1 : 0
  bucket                  = aws_s3_bucket.access_logs[0].id
  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

resource "aws_s3_bucket_server_side_encryption_configuration" "access_logs" {
  count  = var.storage_access_logging_enabled && (local.keep_loki_storage || var.enable_tempo) ? 1 : 0
  bucket = aws_s3_bucket.access_logs[0].id
  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm     = "aws:kms"
      kms_master_key_id = aws_kms_key.access_logs[0].arn
    }
    bucket_key_enabled = true
  }
}

resource "aws_s3_bucket_versioning" "access_logs" {
  count  = var.storage_access_logging_enabled && (local.keep_loki_storage || var.enable_tempo) ? 1 : 0
  bucket = aws_s3_bucket.access_logs[0].id

  versioning_configuration {
    status = "Enabled"
  }
}

resource "aws_s3_bucket_lifecycle_configuration" "access_logs" {
  count  = var.storage_access_logging_enabled && (local.keep_loki_storage || var.enable_tempo) ? 1 : 0
  bucket = aws_s3_bucket.access_logs[0].id
  rule {
    id     = "expire-access-logs"
    status = "Enabled"
    expiration {
      days = 90
    }
    abort_incomplete_multipart_upload {
      days_after_initiation = 7
    }
  }
}

resource "aws_s3_bucket_logging" "loki" {
  count         = local.keep_loki_storage && var.storage_access_logging_enabled ? 1 : 0
  bucket        = aws_s3_bucket.loki[0].id
  target_bucket = aws_s3_bucket.access_logs[0].id
  target_prefix = "loki/"
}

resource "aws_s3_bucket_versioning" "loki" {
  count  = local.keep_loki_storage && var.storage_versioning_enabled ? 1 : 0
  bucket = aws_s3_bucket.loki[0].id

  versioning_configuration {
    status = "Enabled"
  }
}

resource "aws_s3_bucket_server_side_encryption_configuration" "loki" {
  count  = local.keep_loki_storage ? 1 : 0
  bucket = aws_s3_bucket.loki[0].id
  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm     = "aws:kms"
      kms_master_key_id = aws_kms_key.loki[0].arn
    }
    bucket_key_enabled = true
  }
}

resource "aws_s3_bucket_public_access_block" "loki" {
  count                   = local.keep_loki_storage ? 1 : 0
  bucket                  = aws_s3_bucket.loki[0].id
  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

resource "aws_s3_bucket_lifecycle_configuration" "loki" {
  count  = local.keep_loki_storage ? 1 : 0
  bucket = aws_s3_bucket.loki[0].id
  rule {
    id     = "cleanup"
    status = "Enabled"
    abort_incomplete_multipart_upload {
      days_after_initiation = 7
    }
    noncurrent_version_expiration {
      noncurrent_days = 7
    }
  }
}

resource "aws_iam_role" "loki" {
  count = var.enable_loki ? 1 : 0
  name  = "${var.cluster_name}-loki"
  tags  = var.tags

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Action    = ["sts:AssumeRole", "sts:TagSession"]
      Principal = { Service = "pods.eks.amazonaws.com" }
    }]
  })
}

resource "aws_iam_role_policy" "loki" {
  count = var.enable_loki ? 1 : 0
  name  = "s3-access"
  role  = aws_iam_role.loki[0].id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect   = "Allow"
      Action   = ["s3:ListBucket", "s3:GetObject", "s3:PutObject", "s3:DeleteObject"]
      Resource = [aws_s3_bucket.loki[0].arn, "${aws_s3_bucket.loki[0].arn}/*"]
    }]
  })
}

resource "aws_eks_pod_identity_association" "loki" {
  count           = var.enable_loki ? 1 : 0
  cluster_name    = var.cluster_name
  namespace       = var.namespace
  service_account = "loki"
  role_arn        = aws_iam_role.loki[0].arn
}

# LogQL alert rules for the Loki ruler (mounted into the single-binary pod).
resource "kubernetes_config_map_v1" "loki_alert_rules" {
  count = var.enable_loki && var.enable_loki_alerts ? 1 : 0

  metadata {
    name      = "loki-alert-rules"
    namespace = var.namespace
  }
  data = {
    "rules.yaml" = file("${path.module}/rules/loki-rules.yaml")
  }
}

resource "helm_release" "loki" {
  count = var.enable_loki ? 1 : 0

  name             = "loki"
  repository       = "https://grafana.github.io/helm-charts"
  chart            = "loki"
  namespace        = var.namespace
  create_namespace = true
  version          = var.loki_version

  values = [templatefile("${path.module}/values/loki.yaml.tftpl", {
    bucket             = local.loki_bucket
    region             = var.region
    enable_loki_alerts = var.enable_loki_alerts
    alertmanager_url   = var.alertmanager_url
  })]

  depends_on = [aws_eks_pod_identity_association.loki, kubernetes_config_map_v1.loki_alert_rules]
}

###############################################################################
# Tempo (traces) — S3 backed, Pod Identity for bucket access
###############################################################################
resource "aws_s3_bucket" "tempo" {
  count         = var.enable_tempo ? 1 : 0
  bucket        = local.tempo_bucket
  force_destroy = var.storage_force_destroy
  tags          = var.tags
}

resource "aws_s3_bucket_versioning" "tempo" {
  count  = var.enable_tempo && var.storage_versioning_enabled ? 1 : 0
  bucket = aws_s3_bucket.tempo[0].id

  versioning_configuration {
    status = "Enabled"
  }
}

resource "aws_s3_bucket_logging" "tempo" {
  count         = var.enable_tempo && var.storage_access_logging_enabled ? 1 : 0
  bucket        = aws_s3_bucket.tempo[0].id
  target_bucket = aws_s3_bucket.access_logs[0].id
  target_prefix = "tempo/"
}

resource "aws_s3_bucket_server_side_encryption_configuration" "tempo" {
  count  = var.enable_tempo ? 1 : 0
  bucket = aws_s3_bucket.tempo[0].id
  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm     = "aws:kms"
      kms_master_key_id = aws_kms_key.tempo[0].arn
    }
    bucket_key_enabled = true
  }
}

resource "aws_s3_bucket_public_access_block" "tempo" {
  count                   = var.enable_tempo ? 1 : 0
  bucket                  = aws_s3_bucket.tempo[0].id
  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

resource "aws_s3_bucket_lifecycle_configuration" "tempo" {
  count  = var.enable_tempo ? 1 : 0
  bucket = aws_s3_bucket.tempo[0].id
  rule {
    id     = "cleanup"
    status = "Enabled"
    abort_incomplete_multipart_upload {
      days_after_initiation = 7
    }
    noncurrent_version_expiration {
      noncurrent_days = 7
    }
  }
}

resource "aws_iam_role" "tempo" {
  count = var.enable_tempo ? 1 : 0
  name  = "${var.cluster_name}-tempo"
  tags  = var.tags

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Action    = ["sts:AssumeRole", "sts:TagSession"]
      Principal = { Service = "pods.eks.amazonaws.com" }
    }]
  })
}

resource "aws_iam_role_policy" "tempo" {
  count = var.enable_tempo ? 1 : 0
  name  = "s3-access"
  role  = aws_iam_role.tempo[0].id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect   = "Allow"
      Action   = ["s3:ListBucket", "s3:GetObject", "s3:PutObject", "s3:DeleteObject"]
      Resource = [aws_s3_bucket.tempo[0].arn, "${aws_s3_bucket.tempo[0].arn}/*"]
    }]
  })
}

resource "aws_eks_pod_identity_association" "tempo" {
  count           = var.enable_tempo ? 1 : 0
  cluster_name    = var.cluster_name
  namespace       = var.namespace
  service_account = "tempo"
  role_arn        = aws_iam_role.tempo[0].arn
}

resource "helm_release" "tempo" {
  count = var.enable_tempo ? 1 : 0

  name             = "tempo"
  repository       = "https://grafana.github.io/helm-charts"
  chart            = "tempo"
  namespace        = var.namespace
  create_namespace = true
  version          = var.tempo_version

  values = [templatefile("${path.module}/values/tempo.yaml.tftpl", {
    bucket = local.tempo_bucket
    region = var.region
  })]

  depends_on = [aws_eks_pod_identity_association.tempo]
}

###############################################################################
# OpenTelemetry Collector — receives OTLP, exports traces to Tempo
###############################################################################
resource "helm_release" "otel_collector" {
  count = var.enable_otel_collector ? 1 : 0

  name             = "otel-collector"
  repository       = "https://open-telemetry.github.io/opentelemetry-helm-charts"
  chart            = "opentelemetry-collector"
  namespace        = var.namespace
  create_namespace = true
  version          = var.otel_collector_version

  values = [templatefile("${path.module}/values/otel-collector.yaml.tftpl", {
    namespace = var.namespace
  })]

  depends_on = [helm_release.tempo]
}

###############################################################################
# Grafana dashboards (ConfigMaps picked up by the kube-prometheus-stack sidecar)
###############################################################################
resource "kubernetes_config_map_v1" "loki_dashboard" {
  count = var.enable_dashboards && var.enable_loki ? 1 : 0

  metadata {
    name      = "loki-logs-dashboard"
    namespace = var.namespace
    labels    = { grafana_dashboard = "1" }
  }
  data = {
    "loki-logs.json" = file("${path.module}/dashboards/loki.json")
  }

  depends_on = [helm_release.loki]
}

resource "kubernetes_config_map_v1" "tempo_dashboard" {
  count = var.enable_dashboards && var.enable_tempo ? 1 : 0

  metadata {
    name      = "tempo-traces-dashboard"
    namespace = var.namespace
    labels    = { grafana_dashboard = "1" }
  }
  data = {
    "tempo-traces.json" = file("${path.module}/dashboards/tempo.json")
  }

  depends_on = [helm_release.tempo]
}
