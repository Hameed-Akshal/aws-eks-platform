mock_provider "helm" {}

run "disabled" {
  command = plan
  assert {
    condition     = length(helm_release.stack) == 0 && length(helm_release.operator) == 0
    error_message = "No Elastic installation by default."
  }
}
run "loki" {
  command = plan
  variables { logging_backend = "loki" }
  assert {
    condition     = length(helm_release.stack) == 0 && length(helm_release.operator) == 0
    error_message = "Loki must not install ECK."
  }
}
run "both" {
  command = plan
  variables {
    logging_backend = "both"
    node_count      = 3
    volume_gib      = 100
    retention_days  = 30
  }
  assert {
    condition     = length(helm_release.operator) == 1 && yamldecode(helm_release.stack[0].values[0]).volumeGiB == 100 && local.settings.retentionDays == 30
    error_message = "The stack must receive its sizing and retention."
  }
}
run "external_operator" {
  command = plan
  variables {
    logging_backend = "elastic"
    manage_operator = false
    enable_logstash = true
  }
  assert {
    condition     = length(helm_release.operator) == 0 && yamldecode(helm_release.stack[0].values[0]).logstash
    error_message = "External operators must not be reinstalled."
  }
}
run "invalid" {
  command = plan
  variables { logging_backend = "elastc" }
  expect_failures = [var.logging_backend]
}
