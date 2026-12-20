output "network_lab" {
  value = {
    cluster = local.enabled ? local.name : null
    mode    = var.mode
    ui      = local.hubble && var.enable_ui
  }
}
