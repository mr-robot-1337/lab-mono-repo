variable "istio_version" {
  description = "Istio Helm chart version (e.g. 1.32.2)."
  type        = string
  default     = "1.32.2"
}

variable "image_variant" {
  description = "Istio container image variant ('distroless' to minimize OS package CVEs, or '' for default images)."
  type        = string
  default     = "distroless"

  validation {
    condition     = contains(["", "distroless"], var.image_variant)
    error_message = "image_variant must be either '' or 'distroless'."
  }
}

variable "mesh_mode" {
  description = "Istio data plane mode: 'ambient' (ztunnel + waypoints) or 'sidecar' (Envoy sidecar per pod with native SPIRE SDS)."
  type        = string
  default     = "ambient"

  validation {
    condition     = contains(["ambient", "sidecar"], var.mesh_mode)
    error_message = "mesh_mode must be either 'ambient' or 'sidecar'."
  }
}

variable "enable_spire" {
  description = "Configure Istio sidecars and Gateway API gateways to fetch SPIFFE SVIDs directly from SPIRE via csi.spiffe.io."
  type        = bool
  default     = false
}

variable "trust_domain" {
  description = "SPIFFE trust domain for Istio mesh identities (must match SPIRE trustDomain when enable_spire is true)."
  type        = string
  default     = "cluster.local"
}

variable "namespace" {
  description = "Namespace for the Istio control plane and Ambient data plane."
  type        = string
  default     = "istio-system"
}

variable "platform" {
  description = "Istio platform preset (k3d, k3s, kind, etc.)."
  type        = string
  default     = "k3d"

  validation {
    condition     = contains(["k3d", "k3s", "kind", "minikube", "openshift", ""], var.platform)
    error_message = "platform must be a valid Istio global.platform preset."
  }
}

variable "cni_bin_dir" {
  description = "Host CNI binary directory (K3s v1.32+ uses /var/lib/rancher/k3s/data/cni)."
  type        = string
  default     = "/var/lib/rancher/k3s/data/cni"
}

variable "cni_conf_dir" {
  description = "Host CNI configuration directory for K3s/k3d."
  type        = string
  default     = "/var/lib/rancher/k3s/agent/etc/cni/net.d"
}

variable "domain" {
  description = "Base domain served by the shared Istio Ingress Gateway."
  type        = string
  default     = "lab.localhost"
}

variable "gateway_name" {
  description = "Name of the Kubernetes Gateway API Ingress Gateway."
  type        = string
  default     = "istio-ingress"
}

variable "tempo_otlp_service" {
  description = "In-cluster DNS name of the Tempo OTLP gRPC receiver."
  type        = string
  default     = "tempo.observability.svc.cluster.local"
}

variable "tempo_otlp_port" {
  description = "Port of the Tempo OTLP gRPC receiver."
  type        = number
  default     = 4317
}

variable "tracing_sampling_percentage" {
  description = "Percentage of requests sampled for distributed tracing (0-100)."
  type        = number
  default     = 100

  validation {
    condition     = var.tracing_sampling_percentage >= 0 && var.tracing_sampling_percentage <= 100
    error_message = "tracing_sampling_percentage must be between 0 and 100."
  }
}

variable "pqc_mode" {
  description = "Post-quantum TLS 1.3 key exchange mode: 'off', 'hybrid' (X25519MLKEM768 + classical fallback), or 'strict' (X25519MLKEM768 only)."
  type        = string
  default     = "hybrid"

  validation {
    condition     = contains(["off", "hybrid", "strict"], var.pqc_mode)
    error_message = "pqc_mode must be one of 'off', 'hybrid', or 'strict'."
  }
}

variable "enable_https" {
  description = "Enable HTTPS (:443 -> host :8443) TLS 1.3 listener on the shared Istio Ingress Gateway with a generated P-384 lab CA."
  type        = bool
  default     = true
}

variable "state_dir" {
  description = "Directory where the public lab ingress CA certificate (lab-ingress-ca.crt) is exported."
  type        = string
  default     = "/tmp"
}
