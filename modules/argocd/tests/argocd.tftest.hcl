mock_provider "kubernetes" {}
mock_provider "helm" {}

run "deploys_argocd_with_insecure_http_route_and_metrics" {
  command = plan

  variables {
    namespace       = "argocd"
    istio_namespace = "istio-system"
    gateway_name    = "istio-ingress"
    domain          = "lab.localhost"
    http_port       = 8080
    enable_metrics  = true
  }

  assert {
    condition     = kubernetes_namespace_v1.argocd.metadata[0].name == "argocd"
    error_message = "Expected argocd namespace."
  }

  assert {
    condition     = helm_release.argocd.chart == "argo-cd" && helm_release.argocd.repository == "https://argoproj.github.io/argo-helm"
    error_message = "Expected official argoproj argo-cd Helm chart."
  }

  assert {
    condition     = strcontains(helm_release.argocd.values[0], "server.insecure") && strcontains(helm_release.argocd.values[0], "serviceMonitor") && strcontains(helm_release.argocd.values[0], "ghcr.io/mr-robot-1337/argocd") && strcontains(helm_release.argocd.values[0], "v3.6.7-hardened")
    error_message = "Argo CD must enable server.insecure, Prometheus ServiceMonitors, and hardened GHCR image."
  }

  assert {
    condition     = strcontains(helm_release.argocd_route.values[0], "argocd.lab.localhost")
    error_message = "Argo CD HTTPRoute must target argocd.lab.localhost."
  }

  assert {
    condition     = output.argocd_url == "http://argocd.lab.localhost:8080"
    error_message = "Unexpected argocd_url output."
  }
}
