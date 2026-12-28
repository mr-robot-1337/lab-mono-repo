output "cluster_name" {
  description = "Name of the libvirt KVM K3s cluster."
  value       = var.cluster_name
}

output "kubeconfig_path" {
  description = "Path to the generated kubeconfig file for the KVM K3s cluster."
  value       = local.kubeconfig_path
}

output "ssh_private_key_path" {
  description = "Path to the generated SSH private key for accessing KVM VM nodes."
  value       = local.ssh_key_path
}

output "server_ip" {
  description = "Static IPv4 address of the K3s server VM node."
  value       = local.server_ip
}

output "gateway_ip" {
  description = "Host bridge gateway IPv4 address for the libvirt NAT network."
  value       = local.gateway_ip
}

output "node_ips" {
  description = "Map of VM node keys to static IPv4 addresses."
  value       = { for k, v in local.nodes : k => v.ip }
}
