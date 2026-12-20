mock_provider "helm" {}

run "none" {
  command = plan
  assert {
    condition     = length(helm_release.forwarder) == 0
    error_message = "Disabled route created an agent."
  }
}
run "loki" {
  command = plan
  variables { logging_backend = "loki" }
  assert {
    condition     = join(",", output.destinations) == "loki"
    error_message = "Unexpected Loki destinations."
  }
}
run "elastic" {
  command = plan
  variables { logging_backend = "elastic" }
  assert {
    condition     = join(",", output.destinations) == "elasticsearch"
    error_message = "Expected direct TLS ingestion."
  }
}
run "both" {
  command = plan
  variables { logging_backend = "both" }
  assert {
    condition     = join(",", output.destinations) == "loki,elasticsearch" && length(helm_release.forwarder) == 1
    error_message = "Dual routing requires one release and two destinations."
  }
}
run "via_logstash" {
  command = plan
  variables {
    logging_backend = "both"
    enable_logstash = true
  }
  assert {
    condition     = join(",", output.destinations) == "loki,logstash"
    error_message = "Do not send an extra direct copy."
  }
}
run "paused" {
  command = plan
  variables {
    logging_backend = "both"
    enabled         = false
  }
  assert {
    condition     = length(helm_release.forwarder) == 0
    error_message = "Pause must stop collection."
  }
}
run "invalid" {
  command = plan
  variables { logging_backend = "elk" }
  expect_failures = [var.logging_backend]
}
