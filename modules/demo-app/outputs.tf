output "namespace" {
  description = "Ambient-enrolled demo application namespace."
  value       = kubernetes_namespace_v1.demo_app.metadata[0].name
}

output "app_url" {
  description = "External local URL for the Bookinfo demo productpage."
  value       = "http://${local.app_host}:${var.http_port}/productpage"
}

output "waypoint_name" {
  description = "Name of the L7 Waypoint proxy Gateway."
  value       = var.waypoint_name
}
