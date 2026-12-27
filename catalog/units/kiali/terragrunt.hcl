include "root" {
  path   = find_in_parent_folders("root.hcl")
  expose = true
}

terraform {
  source = "${include.root.locals.repo_root}/modules/kiali"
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
  }
  mock_outputs_allowed_terraform_commands = ["init", "validate", "plan", "destroy"]
}

dependency "observability" {
  config_path = values.observability_path

  mock_outputs = {
    prometheus_url = "http://kube-prometheus-stack-prometheus.observability.svc.cluster.local:9090"
    tempo_url      = "http://tempo.observability.svc.cluster.local:3200"
    grafana_url    = "http://grafana.lab.localhost:8080"
  }
  mock_outputs_allowed_terraform_commands = ["init", "validate", "plan", "destroy"]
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
  namespace                = dependency.istio.outputs.namespace
  gateway_name             = dependency.istio.outputs.gateway_name
  domain                   = dependency.istio.outputs.domain
  http_port                = dependency.cluster.outputs.http_port
  prometheus_url           = dependency.observability.outputs.prometheus_url
  tempo_url                = dependency.observability.outputs.tempo_url
  grafana_external_url     = dependency.observability.outputs.grafana_url
  enable_sidecar_injection = values.enable_sidecar_injection
}
