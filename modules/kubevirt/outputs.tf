output "kubevirt_version" {
  description = "Installed KubeVirt release version."
  value       = var.kubevirt_version
}

output "vm_namespace" {
  description = "Namespace hosting KubeVirt VirtualMachines."
  value       = kubernetes_namespace_v1.vms.metadata[0].name
}

output "demo_vm_name" {
  description = "Name of the demo VirtualMachine."
  value       = var.demo_vm_name
}

output "ui_node_port" {
  description = "NodePort exposing KubeVirt Manager UI on the KVM cluster."
  value       = var.ui_node_port
}

output "ui_direct_url" {
  description = "Direct URL for KubeVirt Manager UI on the KVM cluster."
  value       = local.ui_direct_url
}
