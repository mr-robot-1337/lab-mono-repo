variable "istio_namespace" {
  description = "Istio root namespace where mesh-wide PeerAuthentication is applied."
  type        = string
  default     = "istio-system"
}

variable "trust_domain" {
  description = "SPIFFE trust domain used in SPIFFE principal AuthorizationPolicies."
  type        = string
  default     = "lab.local"
}

variable "mtls_mode" {
  description = "Mesh-wide Istio PeerAuthentication mTLS mode (STRICT or PERMISSIVE)."
  type        = string
  default     = "STRICT"

  validation {
    condition     = contains(["STRICT", "PERMISSIVE"], var.mtls_mode)
    error_message = "mtls_mode must be either STRICT or PERMISSIVE."
  }
}

variable "gateway_sa" {
  description = "ServiceAccount name of the Istio Gateway API Ingress Gateway."
  type        = string
  default     = "istio-ingress-istio"
}

variable "observability_namespace" {
  type    = string
  default = "observability"
}

variable "headlamp_namespace" {
  type    = string
  default = "headlamp"
}

variable "argocd_namespace" {
  type    = string
  default = "argocd"
}

variable "demo_app_namespace" {
  type    = string
  default = "demo-app"
}

variable "pqc_mode" {
  description = "Post-quantum TLS 1.3 key exchange enforcement mode on EnvoyFilter ('off', 'hybrid', or 'strict')."
  type        = string
  default     = "hybrid"

  validation {
    condition     = contains(["off", "hybrid", "strict"], var.pqc_mode)
    error_message = "pqc_mode must be one of 'off', 'hybrid', or 'strict'."
  }
}
