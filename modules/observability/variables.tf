variable "namespace" {
  description = "Namespace for the LGTM observability stack."
  type        = string
  default     = "observability"
}

variable "istio_namespace" {
  description = "Namespace where Istio control plane and ztunnel run."
  type        = string
  default     = "istio-system"
}

variable "gateway_name" {
  description = "Name of the shared Istio Ingress Gateway."
  type        = string
  default     = "istio-ingress"
}

variable "domain" {
  description = "Base domain for Grafana HTTPRoute (grafana.<domain>)."
  type        = string
  default     = "lab.localhost"
}

variable "http_port" {
  description = "Host HTTP port used in Grafana root_url."
  type        = number
  default     = 8080
}

variable "grafana_admin_password" {
  description = "Admin password for Grafana in the local lab."
  type        = string
  default     = "lab-admin"
  sensitive   = true
}

variable "kube_prometheus_stack_version" {
  description = "Optional Helm chart version pin for kube-prometheus-stack (null = latest)."
  type        = string
  default     = null
}

variable "loki_version" {
  description = "Optional Helm chart version pin for loki (null = latest)."
  type        = string
  default     = null
}

variable "alloy_version" {
  description = "Optional Helm chart version pin for alloy (null = latest)."
  type        = string
  default     = null
}

variable "tempo_version" {
  description = "Optional Helm chart version pin for tempo (null = latest)."
  type        = string
  default     = null
}
