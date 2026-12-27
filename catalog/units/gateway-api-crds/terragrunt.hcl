include "root" {
  path   = find_in_parent_folders("root.hcl")
  expose = true
}

terraform {
  source = "${include.root.locals.repo_root}/modules/gateway-api-crds"
}

dependency "cluster" {
  config_path = values.cluster_path

  mock_outputs = {
    kubeconfig_path = "/tmp/mock-kubeconfig.yaml"
  }
  mock_outputs_allowed_terraform_commands = ["init", "validate", "plan", "destroy"]
}

inputs = {
  kubeconfig_path     = dependency.cluster.outputs.kubeconfig_path
  gateway_api_version = values.gateway_api_version
  channel             = values.channel
}
