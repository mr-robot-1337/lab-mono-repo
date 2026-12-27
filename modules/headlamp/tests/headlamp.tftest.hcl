mock_provider "kubernetes" {}
mock_provider "helm" {}

run "deploys_headlamp_with_in_cluster_config_and_route" {
  command = plan

  variables {
    namespace                    = "headlamp"
    istio_namespace              = "istio-system"
    gateway_name                 = "istio-ingress"
    domain                       = "lab.localhost"
    http_port                    = 8080
    admin_service_account_name   = "headlamp-admin"
    create_admin_service_account = true
  }

  assert {
    condition     = kubernetes_namespace_v1.headlamp.metadata[0].name == "headlamp"
    error_message = "Expected headlamp namespace."
  }

  assert {
    condition     = helm_release.headlamp.chart == "headlamp" && helm_release.headlamp.repository == "https://kubernetes-sigs.github.io/headlamp/"
    error_message = "Expected official kubernetes-sigs Headlamp Helm chart."
  }

  assert {
    condition     = strcontains(helm_release.headlamp.values[0], "\"inCluster\": true") || strcontains(helm_release.headlamp.values[0], "inCluster: true")
    error_message = "Headlamp must be configured with inCluster=true."
  }

  assert {
    condition     = strcontains(helm_release.headlamp_route.values[0], "headlamp.lab.localhost")
    error_message = "Headlamp HTTPRoute must target headlamp.lab.localhost."
  }

  assert {
    condition     = output.headlamp_url == "http://headlamp.lab.localhost:8080"
    error_message = "Unexpected headlamp_url output."
  }

  assert {
    condition     = output.admin_service_account == "headlamp-admin"
    error_message = "Unexpected admin_service_account output."
  }
}
