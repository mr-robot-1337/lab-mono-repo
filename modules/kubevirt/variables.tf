variable "kubeconfig_path" {
  description = "Path to the kubeconfig file for the KVM K3s cluster."
  type        = string
}

variable "server_ip" {
  description = "IPv4 address of the K3s KVM server node (used to build UI access URL)."
  type        = string
  default     = "192.168.124.11"
}

variable "kubevirt_version" {
  description = "KubeVirt release version to install (e.g., v1.10.0)."
  type        = string
  default     = "v1.10.0"

  validation {
    condition     = can(regex("^v[0-9]+\\.[0-9]+\\.[0-9]+$", var.kubevirt_version))
    error_message = "kubevirt_version must match vX.Y.Z (for example, v1.10.0)."
  }
}

variable "cdi_version" {
  description = "Containerized Data Importer (CDI) release version (e.g., v1.67.0)."
  type        = string
  default     = "v1.67.0"

  validation {
    condition     = can(regex("^v[0-9]+\\.[0-9]+\\.[0-9]+$", var.cdi_version))
    error_message = "cdi_version must match vX.Y.Z (for example, v1.67.0)."
  }
}

variable "kubevirt_manager_version" {
  description = "KubeVirt Manager web UI release version (e.g., v1.5.4)."
  type        = string
  default     = "v1.5.4"

  validation {
    condition     = can(regex("^v[0-9]+\\.[0-9]+\\.[0-9]+$", var.kubevirt_manager_version))
    error_message = "kubevirt_manager_version must match vX.Y.Z (for example, v1.5.4)."
  }
}

variable "use_emulation" {
  description = "Fall back to QEMU software emulation when /dev/kvm is unavailable (false = hardware KVM)."
  type        = bool
  default     = false
}

variable "enable_cdi" {
  description = "Deploy Containerized Data Importer (CDI) for importing cloud images into PVCs."
  type        = bool
  default     = true
}

variable "enable_ui" {
  description = "Deploy KubeVirt Manager web UI and expose it on ui_node_port."
  type        = bool
  default     = true
}

variable "ui_node_port" {
  description = "NodePort used to expose KubeVirt Manager UI on the KVM cluster nodes."
  type        = number
  default     = 30080

  validation {
    condition     = var.ui_node_port >= 30000 && var.ui_node_port <= 32767
    error_message = "ui_node_port must be within the Kubernetes NodePort range (30000-32767)."
  }
}

variable "vm_namespace" {
  description = "Namespace for KubeVirt VM workloads."
  type        = string
  default     = "vms"
}

variable "enable_demo_vm" {
  description = "Deploy a lightweight live-migratable CirrOS demo VirtualMachine."
  type        = bool
  default     = true
}

variable "demo_vm_name" {
  description = "Name of the sample VirtualMachine deployed in vm_namespace."
  type        = string
  default     = "demo-cirros"
}

variable "demo_vm_image" {
  description = "ContainerDisk image for the sample VirtualMachine."
  type        = string
  default     = "quay.io/kubevirt/cirros-container-disk-demo:v1.10.0"
}
