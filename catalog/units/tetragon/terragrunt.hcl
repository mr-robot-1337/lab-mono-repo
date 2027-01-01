include "root" {
  path   = find_in_parent_folders("root.hcl")
  expose = true
}

terraform {
  source = "${include.root.locals.repo_root}/modules/tetragon"
}

dependency "kvm_cluster" {
  config_path = values.kvm_cluster_path

  mock_outputs = {
    kubeconfig_path = "/tmp/mock-kubeconfig-kvm.yaml"
  }
  mock_outputs_allowed_terraform_commands = ["init", "validate", "plan", "destroy"]
}

generate "helm_provider" {
  path      = "providers.tf"
  if_exists = "overwrite_terragrunt"
  contents  = <<-EOF
    provider "helm" {
      kubernetes = {
        config_path = "${dependency.kvm_cluster.outputs.kubeconfig_path}"
      }
    }
  EOF
}

inputs = {
  namespace               = values.namespace
  prometheus_port         = values.prometheus_port
  enable_tracing_policies = values.enable_tracing_policies
  enforcement_mode        = values.enforcement_mode
}
