output "namespace" {
  description = "Namespace where Argo CD is deployed."
  value       = kubernetes_namespace_v1.argocd.metadata[0].name
}

output "argocd_url" {
  description = "External local URL for Argo CD."
  value       = "http://${local.argocd_host}:${var.http_port}"
}

output "initial_admin_secret" {
  description = "Secret name holding the initial Argo CD admin password."
  value       = "argocd-initial-admin-secret"
}
