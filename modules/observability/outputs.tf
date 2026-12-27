output "namespace" {
  description = "Namespace where the LGTM observability stack is installed."
  value       = kubernetes_namespace_v1.observability.metadata[0].name
}

output "prometheus_url" {
  description = "In-cluster Prometheus service URL."
  value       = local.prometheus_url
}

output "loki_url" {
  description = "In-cluster Loki service URL."
  value       = local.loki_url
}

output "tempo_url" {
  description = "In-cluster Tempo HTTP query URL."
  value       = local.tempo_url
}

output "grafana_url" {
  description = "External local URL for Grafana."
  value       = "http://${local.grafana_host}:${var.http_port}"
}
