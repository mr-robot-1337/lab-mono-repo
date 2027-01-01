locals {
  aqua_repo = "https://aquasecurity.github.io/helm-charts/"
}

resource "kubernetes_namespace_v1" "trivy_system" {
  metadata {
    name = var.namespace
    labels = {
      "istio-injection" = "disabled"
    }
  }
}

resource "helm_release" "trivy_operator" {
  name       = "trivy-operator"
  repository = local.aqua_repo
  chart      = "trivy-operator"
  version    = var.trivy_operator_version
  namespace  = kubernetes_namespace_v1.trivy_system.metadata[0].name
  wait       = true
  timeout    = 300

  values = [
    yamlencode({
      targetNamespaces = var.target_namespaces
      operator = {
        scanJobsConcurrentLimit      = var.scan_jobs_concurrent_limit
        vulnerabilityScannerEnabled  = true
        configAuditScannerEnabled    = true
        rbacAssessmentScannerEnabled = true
        exposedSecretScannerEnabled  = true
        sbomGenerationEnabled        = false
        clusterComplianceEnabled     = false
        metricsVulnIdEnabled         = false
        metricsExposedSecretInfo     = true
        metricsConfigAuditInfo       = true
        metricsRbacAssessmentInfo    = true
        scanJobTimeout               = "5m"
      }
      trivy = {
        ignoreUnfixed = false
        resources = {
          requests = {
            cpu    = "50m"
            memory = "128Mi"
          }
          limits = {
            cpu    = "500m"
            memory = "512Mi"
          }
        }
      }
      serviceMonitor = {
        enabled = var.enable_service_monitor
      }
      resources = {
        requests = {
          cpu    = "50m"
          memory = "128Mi"
        }
      }
    })
  ]
}
