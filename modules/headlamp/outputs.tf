output "namespace" {
  description = "Namespace where Headlamp is deployed."
  value       = kubernetes_namespace_v1.headlamp.metadata[0].name
}

output "headlamp_url" {
  description = "External local URL for Headlamp."
  value       = "http://${local.headlamp_host}:${var.http_port}"
}

output "admin_service_account" {
  description = "ServiceAccount name for generating a local Headlamp login token."
  value       = var.admin_service_account_name
}
