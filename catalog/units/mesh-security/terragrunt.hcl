include "root" {
  path   = find_in_parent_folders("root.hcl")
  expose = true
}

terraform {
  source = "${include.root.locals.repo_root}/modules/mesh-security"
}

dependency "cluster" {
  config_path = values.cluster_path

  mock_outputs = {
    kubeconfig_path = "/tmp/mock-kubeconfig.yaml"
  }
  mock_outputs_allowed_terraform_commands = ["init", "validate", "plan", "destroy"]
}

dependency "istio" {
  config_path = values.istio_path

  mock_outputs = {
    namespace    = "istio-system"
    trust_domain = "lab.local"
  }
  mock_outputs_allowed_terraform_commands = ["init", "validate", "plan", "destroy"]
}

dependency "observability" {
  config_path  = values.observability_path
  skip_outputs = true
}

dependency "headlamp" {
  config_path  = values.headlamp_path
  skip_outputs = true
}

dependency "argocd" {
  config_path  = values.argocd_path
  skip_outputs = true
}

dependency "demo_app" {
  config_path  = values.demo_app_path
  skip_outputs = true
}

generate "k8s_providers" {
  path      = "providers.tf"
  if_exists = "overwrite_terragrunt"
  contents  = <<-EOF
    provider "helm" {
      kubernetes = {
        config_path = "${dependency.cluster.outputs.kubeconfig_path}"
      }
    }
  EOF
}

inputs = {
  istio_namespace = dependency.istio.outputs.namespace
  trust_domain    = values.trust_domain
  mtls_mode       = values.mtls_mode
  pqc_mode        = values.pqc_mode
}
