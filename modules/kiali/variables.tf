variable "namespace" {
  description = "Namespace where Kiali is deployed (typically istio-system)."
  type        = string
  default     = "istio-system"
}

variable "kiali_version" {
  description = "Optional Helm chart version pin for kiali-server (null = latest)."
  type        = string
  default     = null
}

variable "gateway_name" {
  description = "Name of the shared Istio Ingress Gateway."
  type        = string
  default     = "istio-ingress"
}

variable "domain" {
  description = "Base domain for Kiali HTTPRoute (kiali.<domain>)."
  type        = string
  default     = "lab.localhost"
}

variable "http_port" {
  description = "Host HTTP port mapped to the cluster loadbalancer."
  type        = number
  default     = 8080
}

variable "prometheus_url" {
  description = "In-cluster Prometheus service URL."
  type        = string
}

variable "tempo_url" {
  description = "In-cluster Tempo HTTP URL."
  type        = string
}

variable "grafana_external_url" {
  description = "Browser-accessible Grafana URL for Kiali deep links."
  type        = string
}

variable "enable_sidecar_injection" {
  description = "Inject a SPIRE-backed Envoy sidecar into Kiali so Kiali communicates over STRICT mTLS."
  type        = bool
  default     = false
}

variable "grafana_internal_url" {
  description = "In-cluster Grafana service URL."
  type        = string
  default     = "http://kube-prometheus-stack-grafana.observability.svc.cluster.local:80"
}
