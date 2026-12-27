output "cluster_name" {
  description = "Name of the provisioned k3d cluster."
  value       = var.cluster_name
}

output "kubeconfig_path" {
  description = "Absolute path to the generated kubeconfig file."
  value       = local.kubeconfig_path
}

output "k3d_config_path" {
  description = "Absolute path to the rendered k3d configuration YAML."
  value       = local_file.k3d_config.filename
}

output "http_port" {
  description = "Host HTTP port mapped to the cluster loadbalancer."
  value       = var.http_port
}

output "https_port" {
  description = "Host HTTPS port mapped to the cluster loadbalancer."
  value       = var.https_port
}
