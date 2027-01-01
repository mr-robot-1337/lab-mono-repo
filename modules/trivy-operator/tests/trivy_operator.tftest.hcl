mock_provider "kubernetes" {}
mock_provider "helm" {}

run "deploys_trivy_operator_with_servicemonitor_and_target_namespaces" {
  command = plan

  variables {
    namespace                  = "trivy-system"
    target_namespaces          = "demo-app,headlamp,argocd"
    scan_jobs_concurrent_limit = 3
    enable_service_monitor     = true
  }

  assert {
    condition     = kubernetes_namespace_v1.trivy_system.metadata[0].name == "trivy-system" && kubernetes_namespace_v1.trivy_system.metadata[0].labels["istio-injection"] == "disabled"
    error_message = "trivy-system namespace must disable Istio sidecar injection so short-lived scan Jobs terminate cleanly."
  }

  assert {
    condition     = helm_release.trivy_operator.chart == "trivy-operator" && strcontains(helm_release.trivy_operator.values[0], "serviceMonitor") && strcontains(helm_release.trivy_operator.values[0], "demo-app,headlamp,argocd")
    error_message = "Trivy Operator must configure ServiceMonitor and targetNamespaces."
  }

  assert {
    condition     = output.namespace == "trivy-system" && output.target_namespaces == "demo-app,headlamp,argocd"
    error_message = "Unexpected trivy-operator outputs."
  }
}

run "rejects_invalid_scan_concurrency" {
  command = plan

  variables {
    scan_jobs_concurrent_limit = 0
  }

  expect_failures = [
    var.scan_jobs_concurrent_limit,
  ]
}
