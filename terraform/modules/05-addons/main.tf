# Resolve the Route53 hosted-zone ARN from the existing zone (not hardcoded).
data "aws_route53_zone" "external_dns" {
  count        = var.enable_external_dns && var.external_dns_zone_name != "" ? 1 : 0
  name         = var.external_dns_zone_name
  private_zone = false
}

data "aws_caller_identity" "current" {}

# Velero backup bucket (created only when Velero is enabled).
resource "aws_s3_bucket" "velero" {
  count         = var.enable_velero ? 1 : 0
  bucket        = "${var.cluster_name}-velero-${data.aws_caller_identity.current.account_id}"
  force_destroy = var.storage_force_destroy
  tags          = var.tags
}

resource "aws_s3_bucket_versioning" "velero" {
  count  = var.enable_velero ? 1 : 0
  bucket = aws_s3_bucket.velero[0].id
  versioning_configuration {
    status = "Enabled"
  }
}

resource "aws_s3_bucket_server_side_encryption_configuration" "velero" {
  count  = var.enable_velero ? 1 : 0
  bucket = aws_s3_bucket.velero[0].id
  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm     = var.storage_kms_key_arn != "" ? "aws:kms" : "AES256"
      kms_master_key_id = var.storage_kms_key_arn != "" ? var.storage_kms_key_arn : null
    }
    bucket_key_enabled = var.storage_kms_key_arn != ""
  }
}

resource "aws_s3_bucket_public_access_block" "velero" {
  count                   = var.enable_velero ? 1 : 0
  bucket                  = aws_s3_bucket.velero[0].id
  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

resource "aws_s3_bucket_lifecycle_configuration" "velero" {
  count  = var.enable_velero ? 1 : 0
  bucket = aws_s3_bucket.velero[0].id

  rule {
    id     = "cleanup"
    status = "Enabled"
    abort_incomplete_multipart_upload {
      days_after_initiation = 7
    }
    noncurrent_version_expiration {
      noncurrent_days = 30
    }
  }
}

locals {
  external_dns_zone_arns = length(data.aws_route53_zone.external_dns) > 0 ? [data.aws_route53_zone.external_dns[0].arn] : []

  # Grafana data sources for Loki + Tempo (when observability stack is deployed).
  grafana_datasources = var.enable_grafana_observability_datasources ? [
    {
      name   = "Loki"
      type   = "loki"
      access = "proxy"
      url    = "http://loki.${var.observability_namespace}.svc.cluster.local:3100"
    },
    {
      name   = "Tempo"
      type   = "tempo"
      access = "proxy"
      url    = "http://tempo.${var.observability_namespace}.svc.cluster.local:3100"
    },
  ] : []

  grafana_ingress = {
    enabled          = var.enable_monitoring_ingress && var.grafana_domain != ""
    ingressClassName = var.monitoring_ingress_class
    annotations      = { "nginx.ingress.kubernetes.io/ssl-redirect" = "true" }
    hosts            = var.grafana_domain != "" ? [var.grafana_domain] : []
    path             = "/"
    pathType         = "Prefix"
  }

  prometheus_ingress = {
    enabled          = var.enable_monitoring_ingress && var.prometheus_domain != ""
    ingressClassName = var.monitoring_ingress_class
    annotations      = { "nginx.ingress.kubernetes.io/ssl-redirect" = "true" }
    hosts            = var.prometheus_domain != "" ? [var.prometheus_domain] : []
    paths            = ["/"]
    pathType         = "Prefix"
  }

  # Alertmanager receivers/routes (only those with a configured secret are added).
  slack_enabled = var.enable_alertmanager_routing && var.slack_webhook_url != ""
  pd_enabled    = var.enable_alertmanager_routing && var.pagerduty_routing_key != ""

  alertmanager_receivers = concat(
    [{ name = "null" }],
    local.slack_enabled ? [{
      name = "slack"
      slack_configs = [{
        api_url       = var.slack_webhook_url
        channel       = var.slack_channel
        send_resolved = true
        title         = "{{ .CommonLabels.alertname }}"
      }]
    }] : [],
    local.pd_enabled ? [{
      name = "pagerduty"
      pagerduty_configs = [{
        routing_key   = var.pagerduty_routing_key
        send_resolved = true
      }]
    }] : [],
  )

  alertmanager_routes = concat(
    local.slack_enabled ? [{
      receiver = "slack"
      matchers = ["severity =~ \"warning|critical\""]
      continue = true
    }] : [],
    local.pd_enabled ? [{
      receiver = "pagerduty"
      matchers = ["severity = \"critical\""]
    }] : [],
  )

  alertmanager_block = var.enable_alertmanager_routing ? {
    config = {
      route = {
        receiver = "null"
        group_by = ["namespace", "alertname"]
        routes   = local.alertmanager_routes
      }
      receivers = local.alertmanager_receivers
    }
  } : {}

  # Grafana SSO (generic OAuth/OIDC) config, rendered into grafana.ini when enabled.
  grafana_ini = var.enable_grafana_sso ? {
    server = {
      root_url = var.grafana_domain != "" ? "https://${var.grafana_domain}" : ""
    }
    "auth.generic_oauth" = {
      enabled         = true
      name            = var.grafana_sso_name
      client_id       = var.grafana_sso_client_id
      client_secret   = var.grafana_sso_client_secret
      scopes          = var.grafana_sso_scopes
      auth_url        = var.grafana_sso_auth_url
      token_url       = var.grafana_sso_token_url
      api_url         = var.grafana_sso_api_url
      allowed_domains = var.grafana_sso_allowed_domains
      allow_sign_up   = true
    }
  } : {}

  grafana_block = merge(
    {
      additionalDataSources    = local.grafana_datasources
      ingress                  = local.grafana_ingress
      defaultDashboardsEnabled = true
      sidecar = {
        dashboards = {
          enabled         = true
          searchNamespace = "ALL"
        }
      }
    },
    var.grafana_admin_password != "" ? { adminPassword = var.grafana_admin_password } : {},
    var.enable_grafana_sso ? { "grafana.ini" = local.grafana_ini } : {},
  )

  # Baseline platform alert rules (rendered into a PrometheusRule by the chart).
  custom_alert_rules = {
    "platform-rules" = {
      groups = [{
        name = "platform.rules"
        rules = [
          {
            alert       = "NodeCPUSaturation"
            expr        = "(100 - (avg by (instance) (rate(node_cpu_seconds_total{mode=\"idle\"}[5m])) * 100)) > 85"
            for         = "10m"
            labels      = { severity = "warning" }
            annotations = { summary = "Node CPU saturated ({{ $labels.instance }})", description = "CPU > 85% for 10m." }
          },
          {
            alert       = "NodeMemorySaturation"
            expr        = "(1 - (node_memory_MemAvailable_bytes / node_memory_MemTotal_bytes)) * 100 > 85"
            for         = "10m"
            labels      = { severity = "warning" }
            annotations = { summary = "Node memory saturated ({{ $labels.instance }})", description = "Memory > 85% for 10m." }
          },
          {
            alert       = "PodCrashLooping"
            expr        = "increase(kube_pod_container_status_restarts_total[15m]) > 3"
            for         = "5m"
            labels      = { severity = "warning" }
            annotations = { summary = "Pod crash looping ({{ $labels.namespace }}/{{ $labels.pod }})", description = "More than 3 restarts in 15m." }
          },
          {
            alert       = "PVCAlmostFull"
            expr        = "kubelet_volume_stats_used_bytes / kubelet_volume_stats_capacity_bytes > 0.85"
            for         = "10m"
            labels      = { severity = "warning" }
            annotations = { summary = "PVC almost full ({{ $labels.namespace }}/{{ $labels.persistentvolumeclaim }})", description = "PVC usage > 85%." }
          },
          {
            alert       = "PVCCritical"
            expr        = "kubelet_volume_stats_used_bytes / kubelet_volume_stats_capacity_bytes > 0.95"
            for         = "5m"
            labels      = { severity = "critical" }
            annotations = { summary = "PVC critically full ({{ $labels.namespace }}/{{ $labels.persistentvolumeclaim }})", description = "PVC usage > 95%." }
          },
          {
            alert       = "KubeNodeNotReady"
            expr        = "kube_node_status_condition{condition=\"Ready\",status=\"true\"} == 0"
            for         = "10m"
            labels      = { severity = "critical" }
            annotations = { summary = "Node not ready ({{ $labels.node }})", description = "Node has been NotReady for 10m." }
          },
          {
            alert       = "CertificateExpiringSoon"
            expr        = "(certmanager_certificate_expiration_timestamp_seconds - time()) < (7 * 24 * 3600)"
            for         = "1h"
            labels      = { severity = "warning" }
            annotations = { summary = "Certificate expiring soon ({{ $labels.name }})", description = "cert-manager certificate expires in < 7 days." }
          },
          {
            alert       = "ColorAppUnavailable"
            expr        = "sum by (deployment) (kube_deployment_status_replicas_available{namespace=\"color-app\",deployment=~\"(green|red|yellow)-app\"}) < 2"
            for         = "10m"
            labels      = { severity = "critical", service = "color-app" }
            annotations = { summary = "Color app availability below target", description = "A color-app deployment has fewer than two available replicas for 10m.", runbook_url = "https://github.com/example/platform-repository/blob/main/CONTRIBUTING.md" }
          },
          {
            alert       = "ColorAppHigh5xxRate"
            expr        = "sum(rate(nginx_ingress_controller_requests{namespace=\"color-app\",status=~\"5..\"}[5m])) / sum(rate(nginx_ingress_controller_requests{namespace=\"color-app\"}[5m])) > 0.05"
            for         = "10m"
            labels      = { severity = "warning", service = "color-app" }
            annotations = { summary = "Color app 5xx rate above 5%", description = "Ingress requests to color-app are returning 5xx responses above the SLO threshold for 10m.", runbook_url = "https://github.com/example/platform-repository/blob/main/CONTRIBUTING.md" }
          },
          {
            alert       = "MSKUnderReplicatedPartitions"
            expr        = "sum(aws_msk_under_replicated_partitions) > 0"
            for         = "5m"
            labels      = { severity = "critical", service = "msk" }
            annotations = { summary = "MSK has under-replicated partitions", description = "Kafka replication health is degraded.", runbook_url = "https://github.com/example/platform-repository/blob/main/CONTRIBUTING.md" }
          },
          {
            alert       = "MSKOfflinePartitions"
            expr        = "sum(aws_msk_offline_partitions_count) > 0"
            for         = "2m"
            labels      = { severity = "critical", service = "msk" }
            annotations = { summary = "MSK has offline partitions", description = "One or more Kafka partitions are unavailable.", runbook_url = "https://github.com/example/platform-repository/blob/main/CONTRIBUTING.md" }
          },
        ]
      }]
    }
  }

  # kube-prometheus-stack value overrides. Default dashboards ship with the chart.
  kube_prometheus_stack_values = {
    grafana = local.grafana_block
    prometheus = {
      ingress = local.prometheus_ingress
      prometheusSpec = {
        ruleSelectorNilUsesHelmValues = false
      }
    }
    alertmanager                 = local.alertmanager_block
    additionalPrometheusRulesMap = var.enable_custom_alert_rules ? local.custom_alert_rules : {}
  }
}

module "eks_blueprints_addons" {
  source  = "aws-ia/eks-blueprints-addons/aws"
  version = "~> 1.0"

  cluster_name      = var.cluster_name
  cluster_endpoint  = var.cluster_endpoint
  cluster_version   = var.cluster_version
  oidc_provider_arn = var.oidc_provider_arn

  eks_addons = {
    aws-ebs-csi-driver = { most_recent = true }
    coredns            = { most_recent = true }
    vpc-cni            = { most_recent = true }
    kube-proxy         = { most_recent = true }
  }

  # Optional platform add-ons (toggled per environment). Each uses the IRSA/Helm
  # wiring provided by the blueprints module.
  enable_external_secrets      = var.enable_external_secrets
  enable_cert_manager          = var.enable_cert_manager
  enable_kube_prometheus_stack = var.enable_kube_prometheus_stack
  enable_gatekeeper            = var.enable_gatekeeper

  # Grafana (from kube-prometheus-stack) data sources for Loki + Tempo, plus
  # optional ingress for Grafana/Prometheus. Default dashboards ship with the chart.
  kube_prometheus_stack = var.enable_kube_prometheus_stack ? {
    values = [yamlencode(local.kube_prometheus_stack_values)]
  } : {}
  enable_argo_rollouts = var.enable_argo_rollouts
  enable_vpa           = var.enable_vpa

  # Velero, scoped to its dedicated backup bucket.
  enable_velero = var.enable_velero
  velero = var.enable_velero ? {
    s3_backup_location = "arn:aws:s3:::${one(aws_s3_bucket.velero[*].id)}/backups"
  } : {}

  # ExternalDNS, scoped to the resolved hosted-zone ARN.
  enable_external_dns            = var.enable_external_dns
  external_dns_route53_zone_arns = local.external_dns_zone_arns

  # AWS Load Balancer Controller, wired to the provisioned VPC.
  enable_aws_load_balancer_controller = var.enable_aws_load_balancer_controller
  aws_load_balancer_controller = {
    set = [
      {
        name  = "vpcId"
        value = var.vpc_id
      }
    ]
  }

  tags = var.tags
}

resource "aws_eks_addon" "pod_identity" {
  cluster_name  = var.cluster_name
  addon_name    = "eks-pod-identity-agent"
  addon_version = var.pod_identity_addon_version != "" ? var.pod_identity_addon_version : null
  tags          = var.tags
}

resource "aws_eks_addon" "cloudwatch_observability" {
  cluster_name = var.cluster_name
  addon_name   = "amazon-cloudwatch-observability"
  tags         = var.tags
}
