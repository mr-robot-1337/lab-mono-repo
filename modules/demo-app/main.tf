locals {
  app_host   = "app.${var.domain}"
  is_ambient = var.mesh_mode == "ambient"

  namespace_labels = local.is_ambient ? {
    "istio.io/dataplane-mode" = "ambient"
    "istio.io/use-waypoint"   = var.waypoint_name
    } : {
    "istio-injection" = "enabled"
  }
}

resource "kubernetes_namespace_v1" "demo_app" {
  metadata {
    name   = var.namespace
    labels = local.namespace_labels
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
      enableWaypoint = local.is_ambient
      waypointName   = var.waypoint_name
      appHost        = local.app_host
      imageTag       = var.bookinfo_image_tag
      enableLoadgen  = var.enable_loadgen
    })
  ]
}
