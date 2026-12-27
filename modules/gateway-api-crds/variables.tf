variable "kubeconfig_path" {
  description = "Path to kubeconfig for the target Kubernetes cluster."
  type        = string
}

variable "gateway_api_version" {
  description = "Kubernetes Gateway API release tag (e.g. v1.7.1)."
  type        = string
  default     = "v1.7.1"

  validation {
    condition     = can(regex("^v[0-9]+\\.[0-9]+\\.[0-9]+$", var.gateway_api_version))
    error_message = "gateway_api_version must follow semver with a leading 'v' (e.g. v1.7.1)."
  }
}

variable "channel" {
  description = "Gateway API CRD release channel: standard or experimental."
  type        = string
  default     = "standard"

  validation {
    condition     = contains(["standard", "experimental"], var.channel)
    error_message = "channel must be either 'standard' or 'experimental'."
  }
}
