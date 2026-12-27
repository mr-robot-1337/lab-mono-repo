variable "server_namespace" {
  description = "Namespace for SPIRE Server and Controller Manager."
  type        = string
  default     = "spire-server"
}

variable "system_namespace" {
  description = "Namespace for SPIRE Agent DaemonSet and SPIFFE CSI Driver."
  type        = string
  default     = "spire-system"
}

variable "trust_domain" {
  description = "SPIFFE trust domain shared across SPIRE and Istio."
  type        = string
  default     = "lab.local"

  validation {
    condition     = can(regex("^[a-z0-9][a-z0-9.-]{1,253}[a-z0-9]$", var.trust_domain)) && var.trust_domain != "example.org"
    error_message = "trust_domain must be a valid non-placeholder SPIFFE trust domain (e.g. lab.local)."
  }
}

variable "cluster_name" {
  description = "Cluster name used by SPIRE k8s_psat node attestor."
  type        = string
  default     = "local"
}

variable "spire_crds_version" {
  description = "Optional Helm chart version pin for spire-crds (null = latest)."
  type        = string
  default     = null
}

variable "spire_version" {
  description = "Optional Helm chart version pin for spire (null = latest)."
  type        = string
  default     = null
}

variable "enable_tornjak" {
  description = "Enable the Tornjak SPIRE management web UI and backend API (lab/dev use)."
  type        = bool
  default     = true
}

variable "istio_namespace" {
  description = "Namespace containing the shared Istio Ingress Gateway."
  type        = string
  default     = "istio-system"
}

variable "gateway_name" {
  description = "Name of the shared Istio Ingress Gateway."
  type        = string
  default     = "istio-ingress"
}

variable "domain" {
  description = "Base domain for Tornjak HTTPRoutes (tornjak.<domain> and tornjak-api.<domain>)."
  type        = string
  default     = "lab.localhost"
}

variable "http_port" {
  description = "Host HTTP port mapped to the cluster loadbalancer."
  type        = number
  default     = 8080
}
