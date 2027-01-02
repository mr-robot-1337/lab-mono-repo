locals {
  argocd_repo = "https://argoproj.github.io/argo-helm"
  argocd_host = "argocd.${var.domain}"
}

resource "kubernetes_namespace_v1" "argocd" {
  metadata {
    name = var.namespace
    labels = var.enable_sidecar_injection ? {
      "istio-injection" = "enabled"
    } : {}
  }
}

resource "helm_release" "argocd" {
  name       = "argocd"
  repository = local.argocd_repo
  chart      = "argo-cd"
  version    = var.argocd_version
  namespace  = kubernetes_namespace_v1.argocd.metadata[0].name
  wait       = true
  timeout    = 600

  values = [
    yamlencode({
      global = {
        domain = local.argocd_host
        image = {
          repository      = var.argocd_image_repository
          tag             = var.argocd_image_tag
          imagePullPolicy = "IfNotPresent"
        }
      }
      configs = {
        params = {
          "server.insecure" = true
        }
      }
      dex = {
        enabled = false
      }
      notifications = {
        enabled = false
      }
      controller = {
        metrics = {
          enabled = var.enable_metrics
          serviceMonitor = {
            enabled = var.enable_metrics
          }
        }
      }
      server = {
        metrics = {
          enabled = var.enable_metrics
          serviceMonitor = {
            enabled = var.enable_metrics
          }
        }
      }
      repoServer = {
        metrics = {
          enabled = var.enable_metrics
          serviceMonitor = {
            enabled = var.enable_metrics
          }
        }
      }
    })
  ]
}

resource "helm_release" "argocd_route" {
  name      = "argocd-route"
  chart     = "${path.module}/charts/argocd-route"
  namespace = kubernetes_namespace_v1.argocd.metadata[0].name
  wait      = true
  timeout   = 180

  values = [
    yamlencode({
      istioNamespace = var.istio_namespace
      gatewayName    = var.gateway_name
      argocdHost     = local.argocd_host
      argocdService  = "argocd-server"
      chartHash      = sha1(join("", [for f in fileset("${path.module}/charts/argocd-route", "**") : filesha1("${path.module}/charts/argocd-route/${f}")]))
    })
  ]

  depends_on = [helm_release.argocd]
}
