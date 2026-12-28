variable "cluster_name" {
  description = "Name prefix for the libvirt KVM K3s cluster resources."
  type        = string
  default     = "lab-kvm"

  validation {
    condition     = can(regex("^[a-z0-9-]+$", var.cluster_name))
    error_message = "cluster_name must contain only lowercase alphanumeric characters and hyphens."
  }
}

variable "k3s_version" {
  description = "K3s version installed natively inside each KVM VM node."
  type        = string
  default     = "v1.37.4+k3s1"

  validation {
    condition     = can(regex("^v[0-9]+\\.[0-9]+\\.[0-9]+\\+k3s[0-9]+$", var.k3s_version))
    error_message = "k3s_version must match vX.Y.Z+k3sN (for example, v1.37.4+k3s1)."
  }
}

variable "node_count" {
  description = "Total number of libvirt VM nodes (1 server + N-1 agents; 2 enables live VM migration)."
  type        = number
  default     = 2

  validation {
    condition     = var.node_count >= 1 && var.node_count <= 4
    error_message = "node_count must be between 1 and 4."
  }
}

variable "vcpu_per_node" {
  description = "Number of vCPUs allocated to each K3s VM node."
  type        = number
  default     = 4

  validation {
    condition     = var.vcpu_per_node >= 2 && var.vcpu_per_node <= 16
    error_message = "vcpu_per_node must be between 2 and 16."
  }
}

variable "memory_mb_per_node" {
  description = "RAM in MiB allocated to each K3s VM node."
  type        = number
  default     = 8192

  validation {
    condition     = var.memory_mb_per_node >= 4096
    error_message = "memory_mb_per_node must be at least 4096 MiB to run K3s and KubeVirt cleanly."
  }
}

variable "disk_size_gb" {
  description = "Thin-provisioned QCOW2 disk size in GiB per K3s VM node."
  type        = number
  default     = 30

  validation {
    condition     = var.disk_size_gb >= 20
    error_message = "disk_size_gb must be at least 20 GiB."
  }
}

variable "base_image_url" {
  description = "URL of the QCOW2 cloud image used as the backing image for K3s VM nodes."
  type        = string
  default     = "https://cloud-images.ubuntu.com/noble/current/noble-server-cloudimg-amd64.img"
}

variable "pool_path" {
  description = "Host directory for the libvirt storage pool (must reside under /var/lib/libvirt/images on SELinux hosts)."
  type        = string
  default     = "/var/lib/libvirt/images/lab-kvm"
}

variable "network_subnet_prefix" {
  description = "First three octets of the dedicated libvirt NAT subnet (e.g., 192.168.124)."
  type        = string
  default     = "192.168.124"

  validation {
    condition     = can(regex("^[0-9]+\\.[0-9]+\\.[0-9]+$", var.network_subnet_prefix))
    error_message = "network_subnet_prefix must be three IPv4 octets (e.g., 192.168.124)."
  }
}

variable "state_dir" {
  description = "Directory where generated SSH key and kubeconfig-kvm.yaml are written."
  type        = string
}

variable "disable_traefik" {
  description = "Disable K3s bundled Traefik ingress controller."
  type        = bool
  default     = true
}
