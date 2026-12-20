# Observability stack: Loki (logs), Tempo (traces), OpenTelemetry Collector.
# Depends on EKS (provider), node group, and core add-ons.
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
  source = "${dirname(find_in_parent_folders("terragrunt.hcl"))}/../modules/10-observability"
}

dependency "eks" {
  config_path = "../eks"
  mock_outputs = {
    cluster_name                       = "${local.env.environment}-${local.env.eks_name}"
    cluster_endpoint                   = "https://mock.eks.amazonaws.com"
    cluster_certificate_authority_data = "bW9jaw=="
  }
  mock_outputs_allowed_terraform_commands = ["validate", "plan", "init"]
}

dependency "node_group" {
  config_path                             = "../node-group"
  mock_outputs                            = { node_group_name = "general" }
  mock_outputs_allowed_terraform_commands = ["validate", "plan", "init"]
}

dependency "addons" {
  config_path                             = "../addons"
  mock_outputs                            = {}
  mock_outputs_allowed_terraform_commands = ["validate", "plan", "init"]
  skip_outputs                            = true
}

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
  cluster_name          = dependency.eks.outputs.cluster_name
  region                = local.env.region
  tags                  = local.tags
  enable_loki           = local.logging.route.loki
  retain_loki_storage = lookup(local.env, "retain_loki_storage", false)
  enable_tempo          = lookup(local.env, "enable_tempo", false)
  enable_otel_collector = lookup(local.env, "enable_otel_collector", false)
  enable_dashboards     = lookup(local.env, "enable_observability_dashboards", false)
  enable_loki_alerts    = local.logging.route.loki && lookup(local.env, "enable_loki_alerts", false)
  storage_force_destroy  = lookup(local.env, "storage_force_destroy", true)
  storage_versioning_enabled = lookup(local.env, "storage_versioning_enabled", false)
  storage_access_logging_enabled = lookup(local.env, "storage_access_logging_enabled", false)
}
