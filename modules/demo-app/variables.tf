variable "namespace" {
  description = "Namespace for the Ambient-enrolled demo microservices application."
  type        = string
  default     = "demo-app"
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

variable "mesh_mode" {
  description = "Istio data plane mode: 'ambient' or 'sidecar'."
  type        = string
  default     = "ambient"

  validation {
    condition     = contains(["ambient", "sidecar"], var.mesh_mode)
    error_message = "mesh_mode must be either 'ambient' or 'sidecar'."
  }
}

variable "waypoint_name" {
  description = "Name of the Istio Ambient L7 Waypoint Gateway in the app namespace."
  type        = string
  default     = "waypoint"
}

variable "domain" {
  description = "Base domain for the demo app HTTPRoute (app.<domain>)."
  type        = string
  default     = "lab.localhost"
}

variable "http_port" {
  description = "Host HTTP port mapped to the cluster loadbalancer."
  type        = number
  default     = 8080
}

variable "bookinfo_image_tag" {
  description = "Image tag for Istio Bookinfo demo containers."
  type        = string
  default     = "1.20.3"
}

variable "enable_loadgen" {
  description = "Deploy a lightweight background traffic generator so Grafana & Kiali populate automatically."
  type        = bool
  default     = true
}
