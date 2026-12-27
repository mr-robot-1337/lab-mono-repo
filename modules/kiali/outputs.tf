output "kiali_url" {
  description = "External local URL for Kiali."
  value       = "http://${local.kiali_host}:${var.http_port}"
}
