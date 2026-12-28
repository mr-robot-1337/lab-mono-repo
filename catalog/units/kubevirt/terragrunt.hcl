include "root" {
  path   = find_in_parent_folders("root.hcl")
  expose = true
}

terraform {
  source = "${include.root.locals.repo_root}/modules/kubevirt"
}

dependency "kvm_cluster" {
  config_path = values.kvm_cluster_path

  mock_outputs = {
    kubeconfig_path = "/tmp/mock-kubeconfig-kvm.yaml"
    server_ip       = "192.168.124.11"
  }
  mock_outputs_allowed_terraform_commands = ["init", "validate", "plan", "destroy"]
}

generate "k8s_providers" {
  path      = "providers.tf"
  if_exists = "overwrite_terragrunt"
  contents  = <<-EOF
    provider "kubernetes" {
      config_path = "${dependency.kvm_cluster.outputs.kubeconfig_path}"
    }

    provider "helm" {
      kubernetes = {
        config_path = "${dependency.kvm_cluster.outputs.kubeconfig_path}"
      }
    }
  EOF
}

inputs = {
  kubeconfig_path          = dependency.kvm_cluster.outputs.kubeconfig_path
  server_ip                = dependency.kvm_cluster.outputs.server_ip
  kubevirt_version         = values.kubevirt_version
  cdi_version              = values.cdi_version
  kubevirt_manager_version = values.kubevirt_manager_version
  use_emulation            = values.use_emulation
  enable_cdi               = values.enable_cdi
  enable_ui                = values.enable_ui
  ui_node_port             = values.ui_node_port
  vm_namespace             = values.vm_namespace
  enable_demo_vm           = values.enable_demo_vm
  demo_vm_name             = values.demo_vm_name
  demo_vm_image            = values.demo_vm_image
}
