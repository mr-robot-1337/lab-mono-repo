mock_provider "helm" {}

run "wires_kiali_to_prometheus_tempo_and_grafana" {
  command = plan

  variables {
    namespace            = "istio-system"
    gateway_name         = "istio-ingress"
    domain               = "lab.localhost"
    http_port            = 8080
    prometheus_url       = "http://kube-prometheus-stack-prometheus.observability.svc.cluster.local:9090"
    tempo_url            = "http://tempo.observability.svc.cluster.local:3200"
    grafana_external_url = "http://grafana.lab.localhost:8080"
  }

  assert {
    condition     = helm_release.kiali_server.chart == "kiali-server"
    error_message = "Expected kiali-server Helm release."
  }

  assert {
    condition     = strcontains(helm_release.kiali_server.values[0], "tempo.observability.svc.cluster.local:3200")
    error_message = "Kiali must point tracing to Tempo."
  }

  assert {
    condition     = strcontains(helm_release.kiali_server.values[0], "http://grafana.lab.localhost:8080")
    error_message = "Kiali must link to external Grafana URL."
  }

  assert {
    condition     = output.kiali_url == "http://kiali.lab.localhost:8080"
    error_message = "Unexpected kiali_url output."
  }
}
