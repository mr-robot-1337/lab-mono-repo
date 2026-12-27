locals {
  kiali_repo = "https://kiali.org/helm-charts"
  kiali_host = "kiali.${var.domain}"
}

resource "helm_release" "kiali_server" {
  name       = "kiali-server"
  repository = local.kiali_repo
  chart      = "kiali-server"
  version    = var.kiali_version
  namespace  = var.namespace
  wait       = true
  timeout    = 300

  values = [
    yamlencode({
      auth = {
        strategy = "anonymous"
      }
      deployment = merge(
        {
          view_only_mode = false
          resources = {
            requests = {
              cpu    = "50m"
              memory = "128Mi"
            }
          }
        },
        var.enable_sidecar_injection ? {
          pod_labels = {
            "sidecar.istio.io/inject" = "true"
          }
        } : {}
      )
      server = {
        web_root = "/"
      }
      external_services = {
        prometheus = {
          url = var.prometheus_url
        }
        grafana = {
          enabled      = true
          external_url = var.grafana_external_url
          internal_url = var.grafana_internal_url
        }
        tracing = {
          enabled      = true
          provider     = "tempo"
          use_grpc     = false
          internal_url = var.tempo_url
          external_url = var.grafana_external_url
          tempo_config = {
            org_id         = "1"
            datasource_uid = "tempo"
            url_format     = "grafana"
          }
        }
      }
    })
  ]
}

resource "helm_release" "kiali_route" {
  name      = "kiali-route"
  chart     = "${path.module}/charts/kiali-route"
  namespace = var.namespace
  wait      = true
  timeout   = 180

  values = [
    yamlencode({
      gatewayName = var.gateway_name
      kialiHost   = local.kiali_host
    })
  ]

  depends_on = [helm_release.kiali_server]
}
