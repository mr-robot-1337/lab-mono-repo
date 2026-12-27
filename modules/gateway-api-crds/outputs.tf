output "gateway_api_version" {
  description = "Installed Gateway API CRD version."
  value       = var.gateway_api_version
}

output "manifest_url" {
  description = "URL of the applied Gateway API CRD manifest."
  value       = local.manifest_url
}
