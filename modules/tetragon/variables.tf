variable "namespace" {
  description = "Namespace where Cilium Tetragon DaemonSet and Operator are installed."
  type        = string
  default     = "kube-system"
}

variable "tetragon_version" {
  description = "Optional Helm chart version pin for cilium/tetragon (null = latest)."
  type        = string
  default     = null
}

variable "prometheus_port" {
  description = "Port where Tetragon exposes Prometheus eBPF runtime metrics."
  type        = number
  default     = 2112
}

variable "enable_tracing_policies" {
  description = "Deploy lab TracingPolicies (sensitive file access & suspicious binary execution)."
  type        = bool
  default     = true
}

variable "enforcement_mode" {
  description = "TracingPolicy response mode: 'audit' (detect & log only) or 'enforce' (Sigkill on sensitive file reads in watched namespaces)."
  type        = string
  default     = "audit"

  validation {
    condition     = contains(["audit", "enforce"], var.enforcement_mode)
    error_message = "enforcement_mode must be either 'audit' or 'enforce'."
  }
}
