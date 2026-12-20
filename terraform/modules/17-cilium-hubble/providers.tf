provider "aws" {
  region              = var.region
  allowed_account_ids = [var.account_id]
}

data "aws_eks_cluster" "lab" {
  count = local.enabled ? 1 : 0
  name  = local.name
  lifecycle {
    precondition {
      condition     = var.environment != "prod" && local.name != var.platform_cluster
      error_message = "Only a separate dev or stage cluster may run LAB-003."
    }
    precondition {
      condition     = !var.enable_ui || local.hubble
      error_message = "The UI requires hubble mode."
    }
    postcondition {
      condition     = lookup(self.tags, "DisposableLab", "") == "LAB-003" && self.status == "ACTIVE"
      error_message = "Require an active, dedicated EKS cluster tagged DisposableLab=LAB-003."
    }
  }
}

# Never fall back to the operator's current kubeconfig when disabled.
locals {
  host      = local.enabled ? data.aws_eks_cluster.lab[0].endpoint : "https://127.0.0.1:1"
  ca        = local.enabled ? base64decode(data.aws_eks_cluster.lab[0].certificate_authority[0].data) : null
  auth_args = ["eks", "get-token", "--region", var.region, "--cluster-name", local.name]
}
provider "helm" {
  kubernetes = {
    host                   = local.host
    cluster_ca_certificate = local.ca
    exec = {
      api_version = "client.authentication.k8s.io/v1beta1"
      command     = "aws"
      args        = local.auth_args
    }
  }
}
provider "kubernetes" {
  host                   = local.host
  cluster_ca_certificate = local.ca
  exec {
    api_version = "client.authentication.k8s.io/v1beta1"
    command     = "aws"
    args        = local.auth_args
  }
}
