include "root" {
  path   = find_in_parent_folders("root.hcl")
  expose = true
}

terraform {
  source = "${include.root.locals.repo_root}/modules/trivy-operator"
}

dependency "cluster" {
  config_path = values.cluster_path

  mock_outputs = {
    kubeconfig_path = "/tmp/mock-kubeconfig.yaml"
  }
  mock_outputs_allowed_terraform_commands = ["init", "validate", "plan", "destroy"]
}

dependency "observability" {
  config_path  = values.observability_path
  skip_outputs = true
}

generate "k8s_providers" {
  path      = "providers.tf"
  if_exists = "overwrite_terragrunt"
  contents  = <<-EOF
    provider "kubernetes" {
      config_path = "${dependency.cluster.outputs.kubeconfig_path}"
    }

    provider "helm" {
      kubernetes = {
        config_path = "${dependency.cluster.outputs.kubeconfig_path}"
      }
    }
  EOF
}

inputs = {
  namespace                  = values.namespace
  target_namespaces          = values.target_namespaces
  scan_jobs_concurrent_limit = values.scan_jobs_concurrent_limit
  enable_service_monitor     = values.enable_service_monitor
}
