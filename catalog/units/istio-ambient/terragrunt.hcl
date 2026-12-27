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
  namespace                   = values.namespace
  platform                    = values.platform
  domain                      = values.domain
  gateway_name                = values.gateway_name
  tempo_otlp_service          = values.tempo_otlp_service
  tempo_otlp_port             = values.tempo_otlp_port
  tracing_sampling_percentage = values.tracing_sampling_percentage
}
