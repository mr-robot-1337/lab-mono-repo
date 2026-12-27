output "trust_domain" {
  description = "SPIFFE trust domain served by SPIRE."
  value       = var.trust_domain
}

output "server_namespace" {
  description = "Namespace where SPIRE Server runs."
  value       = kubernetes_namespace_v1.spire_server.metadata[0].name
}

output "system_namespace" {
  description = "Namespace where SPIRE Agent and SPIFFE CSI Driver run."
  value       = kubernetes_namespace_v1.spire_system.metadata[0].name
}

output "csi_driver_name" {
  description = "Kubernetes CSI driver name exposing the SPIRE Workload API socket."
  value       = "csi.spiffe.io"
}

output "tornjak_url" {
  description = "External local URL for the Tornjak SPIRE UI."
  value       = var.enable_tornjak ? "http://${local.tornjak_host}:${var.http_port}" : null
}

output "tornjak_api_url" {
  description = "External local URL for the Tornjak backend API."
  value       = var.enable_tornjak ? local.tornjak_api_url : null
}
