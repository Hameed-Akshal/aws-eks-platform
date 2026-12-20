# Logging integration. Dependencies run before Helm releases.
locals {
  logging = read_terragrunt_config("${dirname(find_in_parent_folders("terragrunt.hcl"))}/_envcommon/logging.hcl").locals
  env = read_terragrunt_config(find_in_parent_folders("env.hcl")).locals
}

terraform {
  source = "${dirname(find_in_parent_folders("terragrunt.hcl"))}/../modules/14-elastic-stack"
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
  monitor = lookup(local.env, "enable_kube_prometheus_stack", false)
  logging_backend = local.logging.mode
  enable_logstash = local.logging.route.elastic && local.env.enable_logstash
  manage_operator = lookup(local.env, "manage_eck_operator", true)
  node_count = local.env.elastic_nodes
  volume_gib = local.env.elastic_volume_gib
  retention_days = local.env.elastic_retention_days
  snapshot = lookup(local.env, "elastic_snapshot", null)
  storage_class = lookup(local.env, "elastic_storage_class", "")
}
