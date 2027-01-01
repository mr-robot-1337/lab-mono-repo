output "namespace" {
  description = "Namespace where Tetragon is installed."
  value       = var.namespace
}

output "prometheus_port" {
  description = "Prometheus metrics port exposed by Tetragon DaemonSet pods."
  value       = var.prometheus_port
}

output "enforcement_mode" {
  description = "Active TracingPolicy response mode (audit or enforce)."
  value       = var.enforcement_mode
}
