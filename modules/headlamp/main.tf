locals {
  headlamp_repo = "https://kubernetes-sigs.github.io/headlamp/"
  headlamp_host = "headlamp.${var.domain}"
}

resource "kubernetes_namespace_v1" "headlamp" {
  metadata {
    name = var.namespace
    labels = var.enable_sidecar_injection ? {
      "istio-injection" = "enabled"
    } : {}
  }
}

resource "helm_release" "headlamp" {
  name       = "headlamp"
  repository = local.headlamp_repo
  chart      = "headlamp"
  version    = var.headlamp_version
  namespace  = kubernetes_namespace_v1.headlamp.metadata[0].name
  wait       = true
  timeout    = 300

  values = [
    yamlencode({
      replicaCount = 1
      config = {
        inCluster = true
      }
      service = {
        type = "ClusterIP"
        port = 80
      }
      resources = {
        requests = {
          cpu    = "50m"
          memory = "64Mi"
        }
      }
    })
  ]
}

resource "helm_release" "headlamp_route" {
  name      = "headlamp-route"
  chart     = "${path.module}/charts/headlamp-route"
  namespace = kubernetes_namespace_v1.headlamp.metadata[0].name
  wait      = true
  timeout   = 180

  values = [
    yamlencode({
      istioNamespace            = var.istio_namespace
      gatewayName               = var.gateway_name
      headlampHost              = local.headlamp_host
      headlampService           = "headlamp"
      createAdminServiceAccount = var.create_admin_service_account
      adminServiceAccountName   = var.admin_service_account_name
    })
  ]

  depends_on = [helm_release.headlamp]
}
