mock_provider "kubernetes" {}
mock_provider "helm" {}

run "provisions_full_lgtm_stack_and_datasources" {
  command = plan

  variables {
    namespace       = "observability"
    istio_namespace = "istio-system"
    gateway_name    = "istio-ingress"
    domain          = "lab.localhost"
    http_port       = 8080
  }

  assert {
    condition     = kubernetes_namespace_v1.observability.metadata[0].name == "observability"
    error_message = "Expected observability namespace."
  }

  assert {
    condition     = helm_release.kube_prometheus_stack.chart == "kube-prometheus-stack" && helm_release.kube_prometheus_stack.disable_webhooks == true
    error_message = "Expected kube-prometheus-stack Helm release with disable_webhooks enabled for fast, reliable teardown."
  }

  assert {
    condition     = strcontains(helm_release.kube_prometheus_stack.values[0], "enableRemoteWriteReceiver") && strcontains(helm_release.kube_prometheus_stack.values[0], "tracesToLogsV2") && strcontains(helm_release.kube_prometheus_stack.values[0], "retentionSize")
    error_message = "Prometheus remote write receiver, retentionSize cap, and Tempo tracesToLogsV2 correlation must be configured."
  }

  assert {
    condition     = strcontains(helm_release.loki.values[0], "SingleBinary") && strcontains(helm_release.loki.values[0], "retention_enabled") && strcontains(helm_release.loki.values[0], "retention_period") && strcontains(helm_release.loki.values[0], "delete_request_store") && strcontains(helm_release.loki.values[0], "3.6.24") && strcontains(helm_release.loki.values[0], "2.20.1")
    error_message = "Loki must be configured in SingleBinary mode with compactor retention and patched loki/k8s-sidecar image tags."
  }

  assert {
    condition     = strcontains(helm_release.alloy.values[0], "http://loki.observability.svc.cluster.local:3100/loki/api/v1/push") && strcontains(helm_release.alloy.values[0], "distroless")
    error_message = "Grafana Alloy must forward logs to the in-cluster Loki push endpoint and use the distroless image."
  }

  assert {
    condition     = strcontains(helm_release.tempo.values[0], "service-graphs") && strcontains(helm_release.tempo.values[0], "span-metrics") && strcontains(helm_release.tempo.values[0], "2.10.11")
    error_message = "Tempo metricsGenerator must enable service-graphs/span-metrics and use patched 2.10.11 image tag."
  }

  assert {
    condition     = output.grafana_url == "http://grafana.lab.localhost:8080"
    error_message = "Unexpected grafana_url output."
  }
}
