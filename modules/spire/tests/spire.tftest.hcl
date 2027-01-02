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
    condition     = helm_release.spire.chart == "spire" && strcontains(helm_release.spire.values[0], "lab.local") && strcontains(helm_release.spire.values[0], "tornjak-api.lab.localhost:8080") && strcontains(helm_release.spire.values[0], "ec-p384") && strcontains(helm_release.spire.values[0], "pvc") && strcontains(helm_release.spire.values[0], "ghcr.io") && strcontains(helm_release.spire.values[0], "mr-robot-1337/tornjak-frontend") && strcontains(helm_release.spire.values[0], "v2.1.0-hardened")
    error_message = "SPIRE chart must configure trustDomain=lab.local, Tornjak API URL, hardened GHCR tornjak-frontend image, ec-p384 keys, and PVC persistence."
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

run "supports_opt_in_fips_204_ml_dsa_65_key_type" {
  command = plan

  variables {
    trust_domain  = "lab.local"
    ca_key_type   = "ml-dsa-65"
    svid_key_type = "ml-dsa-65"
  }

  assert {
    condition     = strcontains(helm_release.spire.values[0], "ml-dsa-65")
    error_message = "SPIRE module must support FIPS 204 ml-dsa-65 CA and SVID key types."
  }
}

run "rejects_invalid_ca_key_type" {
  command = plan

  variables {
    trust_domain = "lab.local"
    ca_key_type  = "rsa-1024"
  }

  expect_failures = [var.ca_key_type]
}
