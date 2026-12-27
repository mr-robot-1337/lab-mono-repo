locals {
  app_host = "app.${var.domain}"
}

resource "kubernetes_namespace_v1" "demo_app" {
  metadata {
    name = var.namespace
    labels = {
      "istio.io/dataplane-mode" = "ambient"
      "istio.io/use-waypoint"   = var.waypoint_name
    }
  }
}

resource "helm_release" "demo_mesh_app" {
  name      = "demo-mesh-app"
  chart     = "${path.module}/charts/demo-mesh-app"
  namespace = kubernetes_namespace_v1.demo_app.metadata[0].name
  wait      = true
  timeout   = 300

  values = [
    yamlencode({
      istioNamespace = var.istio_namespace
      gatewayName    = var.gateway_name
      waypointName   = var.waypoint_name
      appHost        = local.app_host
      imageTag       = var.bookinfo_image_tag
      enableLoadgen  = var.enable_loadgen
    })
  ]
}
