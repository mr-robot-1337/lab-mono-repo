include "root" {
  path   = find_in_parent_folders("root.hcl")
  expose = true
}

terraform {
  source = "${include.root.locals.repo_root}/modules/kvm-bridge"
}

dependency "kvm_cluster" {
  config_path = values.kvm_cluster_path

  mock_outputs = {
    cluster_name    = "lab-kvm"
    kubeconfig_path = "/tmp/mock-kubeconfig-kvm.yaml"
    server_ip       = "192.168.124.11"
    gateway_ip      = "192.168.124.1"
  }
  mock_outputs_allowed_terraform_commands = ["init", "validate", "plan", "destroy"]
}

dependency "kubevirt" {
  config_path = values.kubevirt_path

  mock_outputs = {
    ui_node_port = 30080
  }
  mock_outputs_allowed_terraform_commands = ["init", "validate", "plan", "destroy"]
}

inputs = {
  kvm_kubeconfig_path     = dependency.kvm_cluster.outputs.kubeconfig_path
  k3d_kubeconfig_path     = "${include.root.locals.repo_root}/.state/kubeconfig-local.yaml"
  kvm_cluster_name        = values.kvm_cluster_name
  kvm_server_ip           = dependency.kvm_cluster.outputs.server_ip
  kvm_gateway_ip          = dependency.kvm_cluster.outputs.gateway_ip
  kvm_ui_node_port        = dependency.kubevirt.outputs.ui_node_port
  k3d_http_port           = values.k3d_http_port
  domain                  = values.domain
  trust_domain            = values.trust_domain
  istio_namespace         = values.istio_namespace
  gateway_name            = values.gateway_name
  argocd_namespace        = values.argocd_namespace
  observability_namespace = values.observability_namespace
}
