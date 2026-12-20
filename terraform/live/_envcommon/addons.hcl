# Core EKS add-ons (blueprints + pod-identity + cloudwatch).
# Depends on EKS and the node group (add-ons need schedulable nodes).
locals {
  logging = read_terragrunt_config("${dirname(find_in_parent_folders("terragrunt.hcl"))}/_envcommon/logging.hcl").locals
  env = read_terragrunt_config(find_in_parent_folders("env.hcl")).locals
  tags = merge({
    Environment = local.env.environment
    ManagedBy   = "terraform"
    Cluster     = "${local.env.environment}-${local.env.eks_name}"
  }, lookup(local.env, "tags", {}))
}

terraform {
  source = "${dirname(find_in_parent_folders("terragrunt.hcl"))}/../modules/05-addons"
}

dependency "eks" {
  config_path = "../eks"
  mock_outputs = {
    cluster_name                       = "${local.env.environment}-${local.env.eks_name}"
    cluster_endpoint                   = "https://mock.eks.amazonaws.com"
    cluster_version                    = local.env.eks_version
    cluster_certificate_authority_data = "bW9jaw=="
    oidc_provider_arn                  = "arn:aws:iam::000000000000:oidc-provider/mock"
  }
  mock_outputs_allowed_terraform_commands = ["validate", "plan", "init"]
}

dependency "node_group" {
  config_path                             = "../node-group"
  mock_outputs                            = { node_group_name = "general" }
  mock_outputs_allowed_terraform_commands = ["validate", "plan", "init"]
}

dependency "vpc" {
  config_path                             = "../vpc"
  mock_outputs                            = { vpc_id = "vpc-mock" }
  mock_outputs_allowed_terraform_commands = ["validate", "plan", "init"]
}

# Helm + Kubernetes providers, wired to the cluster produced by the eks unit.
generate "k8s_providers" {
  path      = "k8s_providers.tf"
  if_exists = "overwrite"
  contents  = <<EOF
data "aws_eks_cluster_auth" "this" {
  name = "${dependency.eks.outputs.cluster_name}"
}

provider "helm" {
  kubernetes = {
    host                   = "${dependency.eks.outputs.cluster_endpoint}"
    cluster_ca_certificate = base64decode("${dependency.eks.outputs.cluster_certificate_authority_data}")
    token                  = data.aws_eks_cluster_auth.this.token
  }
}

provider "kubernetes" {
  host                   = "${dependency.eks.outputs.cluster_endpoint}"
  cluster_ca_certificate = base64decode("${dependency.eks.outputs.cluster_certificate_authority_data}")
  token                  = data.aws_eks_cluster_auth.this.token
}
EOF
}

inputs = {
  cluster_name               = dependency.eks.outputs.cluster_name
  cluster_endpoint           = dependency.eks.outputs.cluster_endpoint
  cluster_version            = dependency.eks.outputs.cluster_version
  oidc_provider_arn          = dependency.eks.outputs.oidc_provider_arn
  pod_identity_addon_version = local.env.pod_identity_addon_version
  tags                       = local.tags

  # Optional add-ons (default off; set in env.hcl to enable).
  enable_external_secrets      = lookup(local.env, "enable_external_secrets", false)
  enable_cert_manager          = lookup(local.env, "enable_cert_manager", false)
  enable_kube_prometheus_stack = lookup(local.env, "enable_kube_prometheus_stack", false)
  enable_gatekeeper            = lookup(local.env, "enable_gatekeeper", false)
  enable_argo_rollouts         = lookup(local.env, "enable_argo_rollouts", false)
  enable_vpa                   = lookup(local.env, "enable_vpa", false)
  enable_velero                = lookup(local.env, "enable_velero", false)
  storage_force_destroy        = lookup(local.env, "storage_force_destroy", true)
  storage_kms_key_arn          = lookup(local.env, "storage_kms_key_arn", "")

  grafana_loki_enabled  = local.logging.route.loki
  grafana_tempo_enabled = lookup(local.env, "enable_tempo", false)
  enable_grafana_observability_datasources = lookup(local.env, "enable_grafana_observability_datasources", false)

  enable_monitoring_ingress = lookup(local.env, "enable_monitoring_ingress", false)
  grafana_domain            = lookup(local.env, "grafana_domain", "")
  prometheus_domain         = lookup(local.env, "prometheus_domain", "")

  # Alertmanager routing. Secrets are read from env vars, not committed to env.hcl.
  enable_alertmanager_routing = lookup(local.env, "enable_alertmanager_routing", false)
  slack_channel               = lookup(local.env, "slack_channel", "#alerts")
  slack_webhook_url           = get_env("SLACK_WEBHOOK_URL", "")
  pagerduty_routing_key       = get_env("PAGERDUTY_ROUTING_KEY", "")

  # Baseline platform alert rules.
  enable_custom_alert_rules = lookup(local.env, "enable_custom_alert_rules", false)

  # Grafana admin password + SSO (secrets from env vars).
  grafana_admin_password      = get_env("GRAFANA_ADMIN_PASSWORD", "")
  enable_grafana_sso          = lookup(local.env, "enable_grafana_sso", false)
  grafana_sso_name            = lookup(local.env, "grafana_sso_name", "OAuth")
  grafana_sso_client_id       = lookup(local.env, "grafana_sso_client_id", "")
  grafana_sso_client_secret   = get_env("GRAFANA_SSO_CLIENT_SECRET", "")
  grafana_sso_auth_url        = lookup(local.env, "grafana_sso_auth_url", "")
  grafana_sso_token_url       = lookup(local.env, "grafana_sso_token_url", "")
  grafana_sso_api_url         = lookup(local.env, "grafana_sso_api_url", "")
  grafana_sso_scopes          = lookup(local.env, "grafana_sso_scopes", "openid email profile")
  grafana_sso_allowed_domains = lookup(local.env, "grafana_sso_allowed_domains", "")

  # ExternalDNS + AWS Load Balancer Controller, sourced from provisioned infra.
  enable_external_dns                 = lookup(local.env, "enable_external_dns", false)
  external_dns_zone_name              = lookup(local.env, "external_dns_zone_name", "")
  enable_aws_load_balancer_controller = lookup(local.env, "enable_aws_load_balancer_controller", false)
  vpc_id                              = dependency.vpc.outputs.vpc_id
}
