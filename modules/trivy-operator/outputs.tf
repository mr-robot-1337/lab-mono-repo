output "namespace" {
  description = "Namespace where Trivy Operator is installed."
  value       = kubernetes_namespace_v1.trivy_system.metadata[0].name
}

output "target_namespaces" {
  description = "Namespaces scanned by Trivy Operator."
  value       = var.target_namespaces
}
