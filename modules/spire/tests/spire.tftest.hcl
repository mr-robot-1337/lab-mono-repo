mock_provider "kubernetes" {}
mock_provider "helm" {}

run "deploys_spire_with_custom_trust_domain_and_csi" {
  command = plan

  variables {
    trust_domain = "lab.local"
    cluster_name = "local"
  }

  assert {
    condition     = kubernetes_namespace_v1.spire_server.metadata[0].name == "spire-server"
    error_message = "Expected spire-server namespace."
  }

  assert {
    condition     = kubernetes_namespace_v1.spire_system.metadata[0].labels["pod-security.kubernetes.io/enforce"] == "privileged"
    error_message = "spire-system namespace must permit privileged SPIRE agent & CSI driver."
  }

  assert {
    condition     = helm_release.spire.chart == "spire" && strcontains(helm_release.spire.values[0], "lab.local") && strcontains(helm_release.spire.values[0], "tornjak-api.lab.localhost:8080")
    error_message = "SPIRE chart must be configured with trustDomain=lab.local and Tornjak API URL."
  }

  assert {
    condition     = output.trust_domain == "lab.local" && output.csi_driver_name == "csi.spiffe.io" && output.tornjak_url == "http://tornjak.lab.localhost:8080"
    error_message = "Unexpected SPIRE module outputs."
  }
}

run "rejects_placeholder_trust_domain" {
  command = plan

  variables {
    trust_domain = "example.org"
  }

  expect_failures = [var.trust_domain]
}
