output "kubevirt_ui_gateway_url" {
  description = "KubeVirt Manager UI URL proxied through the k3d Istio Ingress Gateway."
  value       = "http://${local.kubevirt_ui_host}:${var.k3d_http_port}"
}

output "argocd_cluster_name" {
  description = "Name of the KVM cluster registered in k3d Argo CD."
  value       = var.kvm_cluster_name
}

output "prometheus_remote_write_url" {
  description = "Remote-write endpoint used by KVM Grafana Alloy to push KubeVirt metrics to k3d Prometheus."
  value       = local.prom_remote_write_url
}
