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
  description = "Optional admin password for Grafana (null = Helm chart auto-generates a random Secret)."
  type        = string
  default     = null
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

variable "enable_sidecar_injection" {
  description = "Label observability namespace with istio-injection=enabled for SPIRE-backed sidecar mTLS."
  type        = bool
  default     = false
}

variable "spire_server_namespace" {
  description = "Namespace running SPIRE Server for Prometheus scraping."
  type        = string
  default     = "spire-server"
}

variable "spire_system_namespace" {
  description = "Namespace running SPIRE Agent for Prometheus scraping."
  type        = string
  default     = "spire-system"
}

variable "tempo_version" {
  description = "Optional Helm chart version pin for tempo (null = latest)."
  type        = string
  default     = null
}

variable "prometheus_retention" {
  description = "Time-based retention window for Prometheus TSDB blocks."
  type        = string
  default     = "2d"
}

variable "prometheus_retention_size" {
  description = "Hard size cap for Prometheus TSDB storage (e.g., 2GB)."
  type        = string
  default     = "2GB"
}

variable "loki_retention" {
  description = "Compactor retention period for Loki log chunks and TSDB indexes (e.g., 48h)."
  type        = string
  default     = "48h"
}

variable "loki_image_tag" {
  description = "Image tag override for grafana/loki to pull patched releases ahead of Helm chart defaults."
  type        = string
  default     = "3.6.24"
}

variable "loki_sidecar_image_tag" {
  description = "Image tag override for Loki rules kiwigrid/k8s-sidecar to remediate CVEs in older chart defaults."
  type        = string
  default     = "2.20.1"
}

variable "alloy_distroless" {
  description = "Use the distroless Grafana Alloy container image to minimize OS package CVEs."
  type        = bool
  default     = true
}

variable "tempo_image_tag" {
  description = "Image tag override for grafana/tempo to pull patched 2.x releases ahead of Helm chart defaults."
  type        = string
  default     = "2.10.11"
}
