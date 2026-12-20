output "chaos_lab" {
  value = {
    cluster   = local.enabled ? local.name : null
    mode      = var.mode
    namespace = local.enabled ? "chaos-lab" : null
  }
}
