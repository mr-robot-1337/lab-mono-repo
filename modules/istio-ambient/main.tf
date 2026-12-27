locals {
  istio_repo = "oci://ghcr.io/istio/release/charts"
}

resource "kubernetes_namespace_v1" "istio_system" {
  metadata {
    name = var.namespace
    labels = {
      "topology.istio.io/network" = "lab-network"
    }
  }
}

resource "helm_release" "istio_base" {
  name       = "istio-base"
  repository = local.istio_repo
  chart      = "base"
  version    = var.istio_version
  namespace  = kubernetes_namespace_v1.istio_system.metadata[0].name
  wait       = true
  timeout    = 300

  values = [
    yamlencode({
      defaultRevision = "default"
    })
  ]
}

resource "helm_release" "istio_cni" {
  name       = "istio-cni"
  repository = local.istio_repo
  chart      = "cni"
  version    = var.istio_version
  namespace  = kubernetes_namespace_v1.istio_system.metadata[0].name
  wait       = true
  timeout    = 300

  values = [
    yamlencode({
      profile = "ambient"
      global = {
        platform = var.platform
      }
      cni = {
        cniBinDir  = var.cni_bin_dir
        cniConfDir = var.cni_conf_dir
      }
    })
  ]

  depends_on = [helm_release.istio_base]
}

resource "helm_release" "istiod" {
  name       = "istiod"
  repository = local.istio_repo
  chart      = "istiod"
  version    = var.istio_version
  namespace  = kubernetes_namespace_v1.istio_system.metadata[0].name
  wait       = true
  timeout    = 300

  values = [
    yamlencode({
      profile = "ambient"
      global = {
        platform = var.platform
      }
      meshConfig = {
        accessLogFile     = "/dev/stdout"
        accessLogEncoding = "JSON"
        enableTracing     = true
        defaultConfig = {
          tracing = {}
        }
        extensionProviders = [
          {
            name = "otel-tracing"
            opentelemetry = {
              service = var.tempo_otlp_service
              port    = var.tempo_otlp_port
            }
          }
        ]
      }
    })
  ]

  depends_on = [helm_release.istio_cni]
}

resource "helm_release" "ztunnel" {
  name       = "ztunnel"
  repository = local.istio_repo
  chart      = "ztunnel"
  version    = var.istio_version
  namespace  = kubernetes_namespace_v1.istio_system.metadata[0].name
  wait       = true
  timeout    = 300

  values = [
    yamlencode({
      profile = "ambient"
      global = {
        platform = var.platform
      }
    })
  ]

  depends_on = [helm_release.istiod]
}

resource "helm_release" "ingress_gateway" {
  name      = "istio-ingress-gateway"
  chart     = "${path.module}/charts/istio-ingress-gateway"
  namespace = kubernetes_namespace_v1.istio_system.metadata[0].name
  wait      = true
  timeout   = 300

  values = [
    yamlencode({
      gatewayName               = var.gateway_name
      domain                    = var.domain
      tracingSamplingPercentage = var.tracing_sampling_percentage
    })
  ]

  depends_on = [helm_release.ztunnel]
}
