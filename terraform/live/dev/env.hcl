# =============================================================================
# DEV environment inputs.  Every value here maps 1:1 to a variable in
# terraform/variables.tf.  Copy/adjust for your account.
# =============================================================================
locals {
  # LAB-004 runs on a separate disposable cluster. Ready never starts a fault.
  chaos_lab_mode = "off" # off | baseline | ready

  # LAB-003 uses a separate disposable cluster outside live run-all.
  network_lab_mode = "off" # off | cilium | hubble
  network_lab_ui   = false

  # LAB-002. Only dev and isolated stage support baseline or mesh.
  mesh_lab_mode = "off"
  mesh_kiali    = true
  mesh_weights  = { green = 70, red = 20, yellow = 10 }

  # ---- Core / naming ----
  environment        = "dev"
  region             = "us-east-2"
  # Dev S3 review pilot only; no live Terragrunt unit consumes this setting.
  s3_replication_region = "us-west-2"
  availability_zones = ["us-east-2a", "us-east-2b"]
  eks_name           = "demo"
  eks_version        = "1.35"
  tags = {
    Team = "platform"
  }

  # ---- Networking ----
  vpc_cidr             = "10.10.0.0/16"
  private_subnet_cidrs = ["10.10.0.0/19", "10.10.32.0/19"]
  public_subnet_cidrs  = ["10.10.64.0/19", "10.10.96.0/19"]
  single_nat_gateway   = true # dev: one NAT to save cost (non-HA)

  # ---- EKS API endpoint access ----
  # Private-only endpoint. Cluster-facing CI/admin runners must be in the VPC
  # or on a connected private network.
  # Dev-only public endpoint for GitHub-hosted runner testing. The CIDR is
  # supplied at runtime through EKS_PUBLIC_ACCESS_CIDRS_DEV.
  cluster_endpoint_public_access  = true
  cluster_endpoint_private_access = true
  cluster_public_access_cidrs     = []
  cluster_enabled_log_types       = ["api", "audit", "authenticator"]

  # ---- Node group ----
  node_capacity_type  = "SPOT" # dev can tolerate spot interruptions
  node_instance_types = ["t3.large", "t3a.large"]
  node_desired_size   = 2
  node_min_size       = 1
  node_max_size       = 5

  # ---- Access (IAM -> EKS) ----
  # Supplied at runtime through EKS_ADMIN_ACCESS_ARNS_DEV and
  # EKS_DEVELOPER_USER_DEV; do not commit IAM identities here.

  # ---- Autoscaler (karpenter | cluster-autoscaler | none) ----
  autoscaler                       = "karpenter"
  karpenter_node_instance_families = ["t3", "t3a"]

  # ---- Ingress / ArgoCD ----
  acm_certificate_arn = "" # e.g. arn:aws:acm:us-east-2:462223589569:certificate/xxxx
  argocd_domain       = "argocd.dev.rifathtech.com"

  # ---- Chart versions (override only if you need to pin differently) ----
  metrics_server_version     = "3.12.2"
  cluster_autoscaler_version = "9.43.2"
  ingress_nginx_version      = "4.11.3"
  argocd_version             = "7.7.7"
  karpenter_version          = "1.0.8"
  pod_identity_addon_version = ""

  # ---- Platform add-ons ----
  # Keep dev focused on application development. Stage/prod carry the full
  # observability, backup, policy, and delivery integration set.
  enable_external_secrets             = true
  enable_cert_manager                 = true
  enable_kube_prometheus_stack        = true
  enable_gatekeeper                   = false
  enable_aws_load_balancer_controller = true
  enable_argo_rollouts                = false
  enable_vpa                          = false
  enable_velero                       = false
  enable_keda                         = false
  enable_kyverno                      = true
  enable_falco                        = false
  enable_trivy_operator               = false
  enable_opencost                     = false

  # ExternalDNS is reserved for stage/prod public DNS management.
  enable_external_dns    = false
  external_dns_zone_name = ""

  # Monitoring: ingress, datasources, dashboards, metrics, rules, alerting
  # Keep Grafana/Prometheus internal until an approved auth or source CIDR is configured.
  enable_monitoring_ingress                = false
  grafana_domain                           = "grafana.dev.rifathtech.com"
  prometheus_domain                        = "prometheus.dev.rifathtech.com"
  enable_grafana_observability_datasources = false
  enable_nginx_metrics                     = true
  enable_custom_alert_rules                = true
  enable_alertmanager_routing              = false
  slack_channel                            = "#dev-alerts"

  # Grafana SSO left OFF: requires a real IdP. Fill the fields and set true to enable.
  enable_grafana_sso    = false
  grafana_sso_client_id = ""
  grafana_sso_auth_url  = ""
  grafana_sso_token_url = ""
  grafana_sso_api_url   = ""

  # Loki/Tempo/OTel and log alerting are validated in stage/prod.
  # Application logs. Check CloudWatch collection before enabling a second agent.
  logging_backend = "none"
  enable_log_forwarding = true
  retain_loki_storage = false
  elastic_nodes = 1
  elastic_volume_gib = 20
  elastic_retention_days = 7
  enable_logstash = false
  enable_tempo                    = false
  enable_otel_collector           = false
  enable_observability_dashboards = false
  enable_loki_alerts              = false

  # ---- ECR ----
  ecr_repositories         = ["green", "yellow", "red"]
  ecr_image_tag_mutability = "IMMUTABLE"

  # ---- Amazon MSK ----
  # Opt in only after MSK credentials are configured in the CI/local environment.
  enable_msk                  = false
  msk_cluster_name            = "demo-msk"
  msk_kafka_version           = "3.5.1"
  msk_number_of_broker_nodes  = 2
  msk_broker_instance_type    = "kafka.t3.small"
  msk_broker_ebs_volume_size  = 100
  msk_topic_partitions        = 6
  msk_topic_replication_factor = 2
  msk_topic_retention_ms      = 604800000
  msk_log_retention_in_days   = 14

  # Storage protection. Dev permits cleanup; production must not force-delete data.
  storage_force_destroy      = true
  storage_versioning_enabled = false
  enable_security_services = false
  enable_guardduty         = false
  enable_securityhub       = false
  enable_config            = false
  security_services_owner  = "admin"
  storage_access_logging_enabled = false
  enable_vpc_flow_logs       = true
  vpc_flow_log_retention_in_days = 365
}

# Temporary path-routing fixture for PR #43.
