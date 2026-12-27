variable "namespace" {
  description = "Namespace where Headlamp is deployed."
  type        = string
  default     = "headlamp"
}

variable "headlamp_version" {
  description = "Optional Helm chart version pin for Headlamp (null = latest)."
  type        = string
  default     = null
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
  description = "Base domain for Headlamp HTTPRoute (headlamp.<domain>)."
  type        = string
  default     = "lab.localhost"
}

variable "http_port" {
  description = "Host HTTP port mapped to the cluster loadbalancer."
  type        = number
  default     = 8080
}

variable "admin_service_account_name" {
  description = "ServiceAccount created with cluster-admin RBAC for local lab token login."
  type        = string
  default     = "headlamp-admin"
}

variable "enable_sidecar_injection" {
  description = "Label headlamp namespace with istio-injection=enabled for SPIRE-backed sidecar mTLS."
  type        = bool
  default     = false
}

variable "create_admin_service_account" {
  description = "Create a lab cluster-admin ServiceAccount for Headlamp token authentication."
  type        = bool
  default     = true
}
