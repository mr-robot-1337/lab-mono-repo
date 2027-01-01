include "root" {
  path   = find_in_parent_folders("root.hcl")
  expose = true
}

terraform {
  source = "${include.root.locals.repo_root}/modules/spire"
}

dependency "cluster" {
  config_path = values.cluster_path

  mock_outputs = {
    kubeconfig_path = "/tmp/mock-kubeconfig.yaml"
    cluster_name    = "local"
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
  trust_domain     = values.trust_domain
  cluster_name     = dependency.cluster.outputs.cluster_name
  enable_tornjak   = values.enable_tornjak
  domain           = values.domain
  http_port        = dependency.cluster.outputs.http_port
  ca_key_type      = values.ca_key_type
  svid_key_type    = values.svid_key_type
  persistence_type = values.persistence_type
}
