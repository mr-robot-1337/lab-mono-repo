mock_provider "helm" {}

run "deploys_tetragon_with_prometheus_and_audit_policies" {
  command = plan

  variables {
    namespace               = "kube-system"
    prometheus_port         = 2112
    enable_tracing_policies = true
    enforcement_mode        = "audit"
  }

  assert {
    condition     = helm_release.tetragon.chart == "tetragon" && strcontains(helm_release.tetragon.values[0], "2112") && strcontains(helm_release.tetragon.values[0], "tetragonOperator")
    error_message = "Tetragon Helm release must enable Prometheus metrics on port 2112 and Tetragon Operator."
  }

  assert {
    condition     = length(helm_release.tetragon_policies) == 1 && output.enforcement_mode == "audit" && output.prometheus_port == 2112
    error_message = "Expected tetragon-policies release in audit mode with prometheus_port 2112."
  }
}

run "rejects_invalid_enforcement_mode" {
  command = plan

  variables {
    enforcement_mode = "block-everything"
  }

  expect_failures = [
    var.enforcement_mode,
  ]
}
