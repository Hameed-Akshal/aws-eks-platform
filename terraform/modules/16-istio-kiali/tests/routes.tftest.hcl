mock_provider "helm" {}
mock_provider "kubernetes" {}
mock_provider "aws" {}

variables {
  environment = "dev"
  pages       = { green = "Green", red = "Red", yellow = "Yellow" }
}
run "off" {
  command = plan
  assert {
    condition     = length(helm_release.lab) + length(helm_release.base) + length(helm_release.istiod) + length(helm_release.kiali) + length(kubernetes_namespace_v1.lab) == 0
    error_message = "Off must create nothing."
  }
}
run "baseline" {
  command = plan
  variables { mode = "baseline" }
  assert {
    condition     = !yamldecode(helm_release.lab[0].values[0]).mesh && !output.lab.kiali
    error_message = "Baseline must be unmeshed."
  }
}
run "mesh" {
  command = plan
  variables {
    mode        = "mesh"
    monitor     = true
    environment = "stage"
  }
  assert {
    condition     = output.lab.kiali && yamldecode(helm_release.lab[0].values[0]).weights.green == 70
    error_message = "Expected Kiali and 70% green."
  }
}
run "restore" {
  command = plan
  variables {
    mode    = "mesh"
    kiali   = false
    weights = { green = 100, red = 0, yellow = 0 }
  }
  assert {
    condition     = !output.lab.kiali && output.lab.weights.green == 100
    error_message = "Rollback must send everything to green."
  }
}
run "no_prometheus" {
  command = plan
  variables { mode = "mesh" }
  expect_failures = [helm_release.base]
}
run "no_prod" {
  command = plan
  variables {
    mode        = "baseline"
    environment = "prod"
  }
  expect_failures = [helm_release.base]
}
run "bad_total" {
  command = plan
  variables { weights = { green = 99, red = 1, yellow = 1 } }
  expect_failures = [var.weights]
}
