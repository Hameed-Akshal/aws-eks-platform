# One decision shared by Grafana, Loki, ECK and Fluent Bit.
locals {
  env = read_terragrunt_config("${get_original_terragrunt_dir()}/../env.hcl").locals
  backend = lookup(local.env, "logging_backend", lookup(local.env, "enable_loki", false) ? "loki" : "none")
  # Invalid names and conflicting legacy inputs must fail before a removal plan.
  modes = {
    none    = { loki = false, elastic = false }
    loki    = { loki = true,  elastic = false }
    elastic = { loki = false, elastic = true }
    both    = { loki = true,  elastic = true }
  }
  selected = local.modes[local.backend]
  legacy_matches = lookup(local.env, "enable_loki", local.selected.loki) == local.selected.loki
  mode = local.legacy_matches ? local.backend : "conflicting_enable_loki"
  route = local.modes[local.mode]
}
