variable "namespace" {
  description = "Namespace where Argo CD is deployed."
  type        = string
  default     = "argocd"
}

variable "argocd_version" {
  description = "Optional Helm chart version pin for argo-cd (null = latest)."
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
  description = "Base domain for Argo CD HTTPRoute (argocd.<domain>)."
  type        = string
  default     = "lab.localhost"
}

variable "http_port" {
  description = "Host HTTP port mapped to the cluster loadbalancer."
  type        = number
  default     = 8080
}

variable "enable_sidecar_injection" {
  description = "Label argocd namespace with istio-injection=enabled for SPIRE-backed sidecar mTLS."
  type        = bool
  default     = false
}

variable "enable_metrics" {
  description = "Enable Prometheus metrics and ServiceMonitors for Argo CD components."
  type        = bool
  default     = true
}

variable "argocd_image_repository" {
  description = "Container image repository for Argo CD components (defaults to hardened GHCR wrapper image)."
  type        = string
  default     = "ghcr.io/mr-robot-1337/argocd"
}

variable "argocd_image_tag" {
  description = "Container image tag for Argo CD components."
  type        = string
  default     = "v3.6.7-hardened"
}
