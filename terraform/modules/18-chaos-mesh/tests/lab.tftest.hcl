mock_provider "helm" {}
mock_provider "kubernetes" {}
mock_provider "aws" {
  mock_data "aws_eks_cluster" {
    defaults = {
      tags                  = { DisposableLab = "LAB-004" }
      status                = "ACTIVE"
      endpoint              = "https://test.invalid"
      certificate_authority = [{ data = "bW9jaw==" }]
    }
  }
}
variables {
  environment      = "dev"
  platform_cluster = "dev-demo"
  account_id       = "123456789012"
  pages            = { green = "green", red = "red", yellow = "yellow" }
  region           = "us-east-2"
}
run "disabled" {
  command = plan
  assert {
    condition     = length(data.aws_eks_cluster.lab) + length(helm_release.controller) + length(kubernetes_namespace_v1.lab) + length(helm_release.lab) == 0
    error_message = "Off must not look up a cluster or create resources."
  }
}
run "baseline" {
  command = plan
  variables { mode = "baseline" }
  assert {
    condition     = length(helm_release.controller) == 0 && !yamldecode(helm_release.lab[0].values[0]).ready
    error_message = "Baseline has no controllers or injection permissions."
  }
}
run "ready" {
  command = plan
  variables {
    environment = "stage"
    mode        = "ready"
  }
  assert {
    condition     = output.chaos_lab.cluster == "stage-lab-004" && !yamldecode(helm_release.controller[0].values[0]).clusterScoped && yamldecode(helm_release.controller[0].values[0]).controllerManager.targetNamespace == "chaos-lab"
    error_message = "Controller must target only the stage lab namespace."
  }
}
run "invalid" {
  command = plan
  variables { mode = "inject" }
  expect_failures = [var.mode]
}
run "prod" {
  command = plan
  variables {
    environment = "prod"
    mode        = "ready"
  }
  expect_failures = [data.aws_eks_cluster.lab]
}
run "shared" {
  command = plan
  variables {
    mode             = "baseline"
    platform_cluster = "dev-lab-004"
  }
  expect_failures = [data.aws_eks_cluster.lab]
}
run "no_tag" {
  command = plan
  variables { mode = "ready" }
  override_data {
    target = data.aws_eks_cluster.lab
    values = { tags = {}, status = "ACTIVE", certificate_authority = [{ data = "bW9jaw==" }] }
  }
  expect_failures = [data.aws_eks_cluster.lab]
}
