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

variable "ca_key_type" {
  description = "Cryptographic key type for SPIRE Server CA (ec-p384 CNSA 2.0 baseline, or opt-in FIPS 204 ml-dsa-65/ml-dsa-87)."
  type        = string
  default     = "ec-p384"

  validation {
    condition     = contains(["ec-p256", "ec-p384", "rsa-2048", "rsa-4096", "ml-dsa-65", "ml-dsa-87"], var.ca_key_type)
    error_message = "ca_key_type must be one of ec-p256, ec-p384, rsa-2048, rsa-4096, ml-dsa-65, or ml-dsa-87."
  }
}

variable "svid_key_type" {
  description = "Cryptographic key type for SPIRE Agent and workload X.509-SVIDs."
  type        = string
  default     = "ec-p384"

  validation {
    condition     = contains(["ec-p256", "ec-p384", "rsa-2048", "rsa-4096", "ml-dsa-65", "ml-dsa-87"], var.svid_key_type)
    error_message = "svid_key_type must be one of ec-p256, ec-p384, rsa-2048, rsa-4096, ml-dsa-65, or ml-dsa-87."
  }
}

variable "persistence_type" {
  description = "Storage backend for SPIRE Server SQLite DB and CA keys ('pvc' persists CA across restarts; 'emptyDir' is ephemeral)."
  type        = string
  default     = "pvc"

  validation {
    condition     = contains(["emptyDir", "pvc"], var.persistence_type)
    error_message = "persistence_type must be either 'emptyDir' or 'pvc'."
  }
}

variable "tornjak_frontend_image_registry" {
  description = "Container image registry for tornjak-frontend (e.g. 'ghcr.io' or 'docker.io' for local k3d imports)."
  type        = string
  default     = "ghcr.io"
}

variable "tornjak_frontend_image_repository" {
  description = "Container image repository for tornjak-frontend."
  type        = string
  default     = "mr-robot-1337/tornjak-frontend"
}

variable "tornjak_frontend_image_tag" {
  description = "Container image tag for tornjak-frontend."
  type        = string
  default     = "v2.1.0-hardened"
}

variable "build_local_tornjak_image" {
  description = "Optional: build the hardened node:24-alpine tornjak-frontend image locally and import it into the k3d cluster before deploying SPIRE."
  type        = bool
  default     = false
}
