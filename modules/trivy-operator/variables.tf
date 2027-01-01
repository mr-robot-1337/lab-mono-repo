variable "namespace" {
  description = "Namespace for Trivy Operator and its short-lived scan Jobs."
  type        = string
  default     = "trivy-system"
}

variable "trivy_operator_version" {
  description = "Optional Helm chart version pin for trivy-operator (null = latest)."
  type        = string
  default     = null
}

variable "target_namespaces" {
  description = "Comma-separated namespaces scanned by Trivy Operator (empty = all namespaces)."
  type        = string
  default     = "demo-app,headlamp,argocd,observability,istio-system,spire-server"
}

variable "scan_jobs_concurrent_limit" {
  description = "Maximum number of concurrent Trivy scan Jobs to keep local lab CPU/RAM light."
  type        = number
  default     = 3

  validation {
    condition     = var.scan_jobs_concurrent_limit >= 1 && var.scan_jobs_concurrent_limit <= 20
    error_message = "scan_jobs_concurrent_limit must be between 1 and 20."
  }
}

variable "enable_service_monitor" {
  description = "Create a Prometheus Operator ServiceMonitor to export trivy_* CVE and ConfigAudit metrics."
  type        = bool
  default     = true
}
