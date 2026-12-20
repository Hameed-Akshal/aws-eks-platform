# =============================================================================
# PROD environment inputs.  Carries the concrete values from the original
# single-environment config (account 462223589569, rifathtech.com, ACM cert).
# =============================================================================
locals {
  # LAB-004 runs on a separate disposable cluster. Ready never starts a fault.
  chaos_lab_mode = "off" # off | baseline | ready

  # LAB-003 uses a separate disposable cluster outside live run-all.
  network_lab_mode = "off" # off | cilium | hubble
  network_lab_ui   = false

  # LAB-002. Only dev and isolated stage support baseline or mesh.
  mesh_lab_mode = "off"
  mesh_kiali    = false
  mesh_weights  = { green = 70, red = 20, yellow = 10 }

  # ---- Core / naming ----
  environment        = "prod"
  region             = "us-east-2"
  availability_zones = ["us-east-2a", "us-east-2b"]
  eks_name           = "demo"
  eks_version        = "1.35"
  tags = {
    Team = "platform"
  }

  # ---- Networking ----
  vpc_cidr             = "10.0.0.0/16"
  private_subnet_cidrs = ["10.0.0.0/19", "10.0.32.0/19"]
  public_subnet_cidrs  = ["10.0.64.0/19", "10.0.96.0/19"]
  single_nat_gateway   = false # prod: one NAT per AZ (HA)

  # ---- EKS API endpoint access ----
  # Private-only endpoint. Cluster-facing CI/admin runners must be in the VPC
  # or on a connected private network.
  cluster_endpoint_public_access  = false
  cluster_endpoint_private_access = true
  cluster_public_access_cidrs     = []
  cluster_enabled_log_types       = ["api", "audit", "authenticator", "controllerManager", "scheduler"]

  # ---- Node group ----
  node_capacity_type  = "ON_DEMAND"
  node_instance_types = ["t3.large"]
  node_desired_size   = 3
  node_min_size       = 3
  node_max_size       = 10

  # ---- Access (IAM -> EKS) ----
  # Supplied at runtime through EKS_ADMIN_ACCESS_ARNS_PROD and
  # EKS_DEVELOPER_USER_PROD; do not commit IAM identities here.

  # ---- Autoscaler ----
  autoscaler                       = "karpenter"
  karpenter_node_instance_families = ["t3", "t3a", "m6i", "m6a"]

  # ---- Ingress / ArgoCD ----
  acm_certificate_arn = "arn:aws:acm:us-east-2:462223589569:certificate/775ce7ac-9f55-4dd3-b3a1-33de2cd051d5"
  argocd_domain       = "argocd.rifathtech.com"

  # ---- Chart versions ----
  metrics_server_version     = "3.12.2"
  cluster_autoscaler_version = "9.43.2"
  ingress_nginx_version      = "4.11.3"
  argocd_version             = "7.7.7"
  karpenter_version          = "1.0.8"
  pod_identity_addon_version = ""

  # ---- Optional platform add-ons (set true to install) ----
  enable_external_secrets      = true
  enable_cert_manager          = true
  enable_kube_prometheus_stack = true
  enable_gatekeeper            = true

  enable_external_dns                 = true
  external_dns_zone_name              = "rifathtech.com" # existing public Route53 zone (looked up at apply)
  enable_aws_load_balancer_controller = true

  enable_argo_rollouts = true
  enable_vpa           = true
  enable_keda          = true
  enable_kyverno       = true

  enable_velero = true

  # Observability (Loki/Tempo/OTel) — own Terragrunt unit
  # Application logs. Check CloudWatch collection before enabling a second agent.
  logging_backend = "both"
  enable_log_forwarding = true
  retain_loki_storage = true
  elastic_nodes = 3
  elastic_volume_gib = 100
  elastic_retention_days = 30
  enable_logstash = false
  enable_tempo          = true
  enable_otel_collector = true

  # Add Loki/Tempo data sources to Grafana (kube-prometheus-stack)
  enable_grafana_observability_datasources = true

  # Security & cost tooling
  enable_falco          = true
  enable_trivy_operator = true
  enable_opencost       = true

  # Keep Grafana/Prometheus internal until an approved auth or source CIDR is configured.
  enable_monitoring_ingress = false
  grafana_domain            = "grafana.rifathtech.com"
  prometheus_domain         = "prometheus.rifathtech.com"

  # Loki/Tempo Grafana dashboards (ConfigMaps)
  enable_observability_dashboards = true

  # Loki log-based alerts (ruler -> Alertmanager)
  enable_loki_alerts = true

  # ingress-nginx Prometheus metrics + ServiceMonitor
  enable_nginx_metrics = true

  # Alertmanager routing (set SLACK_WEBHOOK_URL / PAGERDUTY_ROUTING_KEY as env vars)
  enable_alertmanager_routing = true
  slack_channel               = "#prod-alerts"

  # Baseline platform alert rules (node/pod/PVC/cert)
  enable_custom_alert_rules = true

  # Grafana SSO (set GRAFANA_ADMIN_PASSWORD / GRAFANA_SSO_CLIENT_SECRET as env vars).
  # Fill the IdP URLs + client id below and flip to true to enable.
  enable_grafana_sso    = false
  grafana_sso_client_id = ""
  grafana_sso_auth_url  = "" # e.g. https://idp.example.com/authorize
  grafana_sso_token_url = "" # e.g. https://idp.example.com/oauth/token
  grafana_sso_api_url   = "" # e.g. https://idp.example.com/userinfo

  # ---- ECR ----
  ecr_repositories         = ["green", "yellow", "red"]
  ecr_image_tag_mutability = "IMMUTABLE"

  # ---- Amazon MSK ----
  enable_msk                   = false
  msk_cluster_name             = "demo-msk"
  msk_kafka_version            = "3.5.1"
  msk_number_of_broker_nodes   = 2
  msk_broker_instance_type     = "kafka.m5.large"
  msk_broker_ebs_volume_size   = 100
  msk_topic_partitions         = 6
  msk_topic_replication_factor = 2
  msk_topic_retention_ms       = 604800000
  msk_log_retention_in_days    = 30

  # Protect Velero, Loki, and Tempo data from accidental environment destroy.
  storage_force_destroy      = false
  storage_versioning_enabled = true
  enable_security_services = false
  enable_guardduty         = false
  enable_securityhub       = false
  enable_config            = false
  security_services_owner  = "admin"
  storage_access_logging_enabled = true
  enable_vpc_flow_logs       = true
  vpc_flow_log_retention_in_days = 365
}
