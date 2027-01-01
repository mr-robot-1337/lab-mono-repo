locals {
  cluster_name     = "lab-kvm"
  k3s_version      = "v1.37.4+k3s1"
  kubevirt_version = "v1.10.0"
  domain           = "lab.localhost"
  trust_domain     = "lab.local"
}

unit "kvm_cluster" {
  source = "../../catalog/units/libvirt-k3s-cluster"
  path   = "00-kvm-cluster"

  values = {
    cluster_name          = local.cluster_name
    k3s_version           = local.k3s_version
    node_count            = 2
    vcpu_per_node         = 4
    memory_mb_per_node    = 8192
    disk_size_gb          = 30
    base_image_url        = "https://cloud-images.ubuntu.com/noble/current/noble-server-cloudimg-amd64.img"
    pool_path             = "/var/lib/libvirt/images/lab-kvm"
    network_subnet_prefix = "192.168.124"
    disable_traefik       = true
  }
}

unit "kubevirt" {
  source = "../../catalog/units/kubevirt"
  path   = "10-kubevirt"

  values = {
    kvm_cluster_path         = "../00-kvm-cluster"
    kubevirt_version         = local.kubevirt_version
    cdi_version              = "v1.67.0"
    kubevirt_manager_version = "v1.5.4"
    use_emulation            = false
    enable_cdi               = true
    enable_ui                = true
    ui_node_port             = 30080
    vm_namespace             = "vms"
    enable_demo_vm           = true
    demo_vm_name             = "demo-cirros"
    demo_vm_image            = "quay.io/kubevirt/cirros-container-disk-demo:v1.10.0"
  }
}

unit "tetragon" {
  source = "../../catalog/units/tetragon"
  path   = "15-tetragon"

  values = {
    kvm_cluster_path        = "../00-kvm-cluster"
    namespace               = "kube-system"
    prometheus_port         = 2112
    enable_tracing_policies = true
    enforcement_mode        = "audit"
  }
}

unit "kvm_bridge" {
  source = "../../catalog/units/kvm-bridge"
  path   = "20-kvm-bridge"

  values = {
    kvm_cluster_path              = "../00-kvm-cluster"
    kubevirt_path                 = "../10-kubevirt"
    kvm_cluster_name              = "local-kvm"
    k3d_http_port                 = 8080
    k3d_https_port                = 8443
    enable_pqc_https_remote_write = true
    domain                        = local.domain
    trust_domain                  = local.trust_domain
    istio_namespace               = "istio-system"
    gateway_name                  = "istio-ingress"
    argocd_namespace              = "argocd"
    observability_namespace       = "observability"
  }
}
