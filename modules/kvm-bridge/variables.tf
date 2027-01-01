variable "kvm_kubeconfig_path" {
  description = "Path to the kubeconfig file for the libvirt KVM K3s cluster."
  type        = string
}

variable "k3d_kubeconfig_path" {
  description = "Path to the kubeconfig file for the rootless k3d cluster."
  type        = string
}

variable "kvm_cluster_name" {
  description = "Logical name of the KVM cluster registered in Argo CD and Prometheus labels."
  type        = string
  default     = "local-kvm"
}

variable "kvm_server_ip" {
  description = "Static IPv4 address of the KVM K3s API server node."
  type        = string
  default     = "192.168.124.11"
}

variable "kvm_gateway_ip" {
  description = "Host libvirt bridge IPv4 address reachable from KVM VMs (to reach k3d port 8080)."
  type        = string
  default     = "192.168.124.1"
}

variable "kvm_ui_node_port" {
  description = "NodePort where KubeVirt Manager UI is exposed on the KVM cluster."
  type        = number
  default     = 30080
}

variable "k3d_http_port" {
  description = "Host HTTP port of the k3d Istio Ingress Gateway."
  type        = number
  default     = 8080
}

variable "k3d_https_port" {
  description = "Host HTTPS port of the k3d Istio Ingress Gateway (TLS 1.3 + X25519MLKEM768)."
  type        = number
  default     = 8443
}

variable "enable_pqc_https_remote_write" {
  description = "Send cross-cluster Prometheus remote-write over HTTPS (:8443, TLS 1.3 + X25519MLKEM768) trusting k3d_ingress_ca_cert_path."
  type        = bool
  default     = true
}

variable "k3d_ingress_ca_cert_path" {
  description = "Path to the exported Lab Ingress CA certificate (.state/lab-ingress-ca.crt) for HTTPS remote-write verification."
  type        = string
  default     = ""
}

variable "domain" {
  description = "Base lab domain on the k3d Istio Ingress Gateway."
  type        = string
  default     = "lab.localhost"
}

variable "trust_domain" {
  description = "SPIFFE trust domain used by the k3d Istio mesh for AuthorizationPolicy rules."
  type        = string
  default     = "lab.local"
}

variable "istio_namespace" {
  description = "Istio namespace on the k3d cluster."
  type        = string
  default     = "istio-system"
}

variable "gateway_name" {
  description = "Shared Gateway API Gateway name on the k3d cluster."
  type        = string
  default     = "istio-ingress"
}

variable "argocd_namespace" {
  description = "Argo CD namespace on the k3d cluster."
  type        = string
  default     = "argocd"
}

variable "observability_namespace" {
  description = "Observability namespace on the k3d cluster."
  type        = string
  default     = "observability"
}

variable "alloy_version" {
  description = "Optional Helm chart version pin for Grafana Alloy on the KVM cluster (null = latest)."
  type        = string
  default     = null
}
