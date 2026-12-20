mock_provider "helm" {}
mock_provider "kubernetes" {}
mock_provider "aws" {
  mock_data "aws_eks_cluster" {
    defaults = {
      tags                  = { DisposableLab = "LAB-003" }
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
  region           = "us-east-2"
}
run "disabled" {
  command = plan
  assert {
    condition     = length(data.aws_eks_cluster.lab) + length(helm_release.cilium) + length(kubernetes_namespace_v1.lab) + length(helm_release.probes) == 0
    error_message = "Off must not look up a cluster or create resources."
  }
}
run "policy_only" {
  command = plan
  variables { mode = "cilium" }
  assert {
    condition     = !yamldecode(helm_release.cilium[0].values[1]).hubble.enabled && yamldecode(helm_release.cilium[0].values[0]).cni.chainingMode == "aws-cni"
    error_message = "Chain without Hubble."
  }
}
run "observed" {
  command = plan
  variables {
    environment = "stage"
    mode        = "hubble"
    enable_ui   = true
  }
  assert {
    condition     = output.network_lab.cluster == "stage-lab-003" && yamldecode(helm_release.cilium[0].values[1]).hubble.relay.enabled && output.network_lab.ui
    error_message = "Expected separate stage target with Relay and UI."
  }
}
run "prod" {
  command = plan
  variables {
    environment = "prod"
    mode        = "cilium"
  }
  expect_failures = [data.aws_eks_cluster.lab]
}
run "shared" {
  command = plan
  variables {
    mode             = "hubble"
    platform_cluster = "dev-lab-003"
  }
  expect_failures = [data.aws_eks_cluster.lab]
}
run "no_tag" {
  command = plan
  variables { mode = "cilium" }
  override_data {
    target = data.aws_eks_cluster.lab
    values = { tags = {}, status = "ACTIVE", certificate_authority = [{ data = "bW9jaw==" }] }
  }
  expect_failures = [data.aws_eks_cluster.lab]
}
run "no_relay" {
  command = plan
  variables {
    mode      = "cilium"
    enable_ui = true
  }
  expect_failures = [data.aws_eks_cluster.lab]
}
