locals {
  cilium_repo = "https://helm.cilium.io"
}

resource "helm_release" "tetragon" {
  name       = "tetragon"
  repository = local.cilium_repo
  chart      = "tetragon"
  version    = var.tetragon_version
  namespace  = var.namespace
  wait       = true
  timeout    = 300

  values = [
    yamlencode({
      tetragon = {
        enableProcessCred = true
        enableProcessNs   = true
        prometheus = {
          enabled = true
          port    = var.prometheus_port
        }
        resources = {
          requests = {
            cpu    = "50m"
            memory = "128Mi"
          }
        }
      }
      tetragonOperator = {
        enabled = true
        resources = {
          requests = {
            cpu    = "25m"
            memory = "64Mi"
          }
        }
      }
    })
  ]
}

resource "helm_release" "tetragon_policies" {
  count = var.enable_tracing_policies ? 1 : 0

  name      = "tetragon-policies"
  chart     = "${path.module}/charts/tetragon-policies"
  namespace = var.namespace
  wait      = true
  timeout   = 180

  values = [
    yamlencode({
      enforcementMode = var.enforcement_mode
      chartHash       = sha1(join("", [for f in fileset("${path.module}/charts/tetragon-policies", "**") : filesha1("${path.module}/charts/tetragon-policies/${f}")]))
    })
  ]

  depends_on = [helm_release.tetragon]
}
