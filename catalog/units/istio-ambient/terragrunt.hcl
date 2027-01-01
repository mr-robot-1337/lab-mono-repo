include "root" {
  path   = find_in_parent_folders("root.hcl")
  expose = true
}

terraform {
  source = "${include.root.locals.repo_root}/modules/istio-ambient"
}

dependency "cluster" {
  config_path = values.cluster_path

  mock_outputs = {
    kubeconfig_path = "/tmp/mock-kubeconfig.yaml"
    http_port       = 8080
  }
  mock_outputs_allowed_terraform_commands = ["init", "validate", "plan", "destroy"]
}

dependency "gateway_api" {
  config_path  = values.gateway_api_path
  skip_outputs = true
}

dependency "spire" {
  config_path = values.spire_path

  mock_outputs = {
    trust_domain = "lab.local"
  }
  mock_outputs_allowed_terraform_commands = ["init", "validate", "plan", "destroy"]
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
  istio_version               = values.istio_version
  mesh_mode                   = values.mesh_mode
  enable_spire                = values.enable_spire
  trust_domain                = dependency.spire.outputs.trust_domain
  namespace                   = values.namespace
  platform                    = values.platform
  domain                      = values.domain
  gateway_name                = values.gateway_name
  tempo_otlp_service          = values.tempo_otlp_service
  tempo_otlp_port             = values.tempo_otlp_port
  tracing_sampling_percentage = values.tracing_sampling_percentage
  pqc_mode                    = values.pqc_mode
  enable_https                = values.enable_https
  state_dir                   = "${include.root.locals.repo_root}/.state"
}
