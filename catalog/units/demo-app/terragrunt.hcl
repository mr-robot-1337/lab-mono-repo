include "root" {
  path   = find_in_parent_folders("root.hcl")
  expose = true
}

terraform {
  source = "${include.root.locals.repo_root}/modules/demo-app"
}

dependency "cluster" {
  config_path = values.cluster_path

  mock_outputs = {
    kubeconfig_path = "/tmp/mock-kubeconfig.yaml"
    http_port       = 8080
  }
  mock_outputs_allowed_terraform_commands = ["init", "validate", "plan", "destroy"]
}

dependency "istio" {
  config_path = values.istio_path

  mock_outputs = {
    namespace    = "istio-system"
    gateway_name = "istio-ingress"
    domain       = "lab.localhost"
    mesh_mode    = "sidecar"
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
  namespace          = values.namespace
  istio_namespace    = dependency.istio.outputs.namespace
  gateway_name       = dependency.istio.outputs.gateway_name
  mesh_mode          = values.mesh_mode
  waypoint_name      = values.waypoint_name
  domain             = dependency.istio.outputs.domain
  http_port          = dependency.cluster.outputs.http_port
  bookinfo_image_tag = values.bookinfo_image_tag
  enable_loadgen     = values.enable_loadgen
}
