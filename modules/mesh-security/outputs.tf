output "mtls_mode" {
  description = "Enforced mesh-wide mTLS mode."
  value       = var.mtls_mode
}

output "trust_domain" {
  description = "SPIFFE trust domain enforced by AuthorizationPolicies."
  value       = var.trust_domain
}
