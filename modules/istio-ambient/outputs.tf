output "namespace" {
  description = "Namespace where Istio Ambient is installed."
  value       = kubernetes_namespace_v1.istio_system.metadata[0].name
}

output "istio_version" {
  description = "Installed Istio version."
  value       = var.istio_version
}

output "gateway_name" {
  description = "Name of the shared Istio Gateway API Ingress Gateway."
  value       = var.gateway_name
}

output "gateway_namespace" {
  description = "Namespace of the shared Istio Ingress Gateway."
  value       = kubernetes_namespace_v1.istio_system.metadata[0].name
}

output "domain" {
  description = "Base domain served by the Ingress Gateway."
  value       = var.domain
}

output "trust_domain" {
  description = "SPIFFE trust domain configured for the Istio mesh."
  value       = var.trust_domain
}

output "mesh_mode" {
  description = "Active Istio data plane mode (ambient or sidecar)."
  value       = var.mesh_mode
}

output "pqc_mode" {
  description = "Active post-quantum TLS 1.3 key exchange mode (off, hybrid, or strict)."
  value       = var.pqc_mode
}

output "ingress_ca_cert_path" {
  description = "Path to the exported public Lab Ingress CA certificate for HTTPS verification."
  value       = local.ingress_ca_cert_out
}
