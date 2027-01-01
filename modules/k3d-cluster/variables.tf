variable "cluster_name" {
  description = "Name of the k3d (k3s) cluster."
  type        = string
  default     = "lab"

  validation {
    condition     = can(regex("^[a-z0-9][a-z0-9-]{0,30}[a-z0-9]$", var.cluster_name))
    error_message = "cluster_name must be lowercase alphanumeric with optional hyphens (2-32 chars)."
  }
}

variable "k3s_image" {
  description = "Container image for k3s nodes."
  type        = string
  default     = "rancher/k3s:v1.37.4-k3s1"
}

variable "servers" {
  description = "Number of k3s server (control-plane) nodes."
  type        = number
  default     = 1

  validation {
    condition     = var.servers >= 1 && var.servers % 2 == 1
    error_message = "servers must be an odd positive integer (e.g. 1 or 3)."
  }
}

variable "agents" {
  description = "Number of k3s agent (worker) nodes."
  type        = number
  default     = 2

  validation {
    condition     = var.agents >= 0 && var.agents <= 10
    error_message = "agents must be between 0 and 10."
  }
}

variable "http_port" {
  description = "Host port forwarded to k3d loadbalancer port 80."
  type        = number
  default     = 8080

  validation {
    condition     = var.http_port >= 80 && var.http_port <= 65535
    error_message = "http_port must be a valid TCP port (80-65535)."
  }
}

variable "https_port" {
  description = "Host port forwarded to k3d loadbalancer port 443."
  type        = number
  default     = 8443

  validation {
    condition     = var.https_port >= 443 && var.https_port <= 65535
    error_message = "https_port must be a valid TCP port (443-65535)."
  }
}

variable "api_port" {
  description = "Host port bound to the Kubernetes API server."
  type        = number
  default     = 6550
}

variable "state_dir" {
  description = "Directory where rendered k3d config and kubeconfig are written."
  type        = string
}

variable "disable_traefik" {
  description = "Disable bundled Traefik ingress controller so Istio Gateway owns ingress."
  type        = bool
  default     = true
}

variable "enable_rootless_mode" {
  description = "Enable rootless Docker/Podman compatibility (KubeletInUserNamespace feature gate and kube-proxy masquerade-all for non-init netns without br_netfilter)."
  type        = bool
  default     = true
}
