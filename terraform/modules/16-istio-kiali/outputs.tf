output "lab" {
  value = {
    mode    = var.mode
    kiali   = length(helm_release.kiali) > 0
    weights = local.mesh ? var.weights : null
  }
}
