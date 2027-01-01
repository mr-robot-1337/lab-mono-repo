mock_provider "helm" {}

run "enforces_strict_mtls_and_spiffe_trust_domain" {
  command = plan

  variables {
    istio_namespace = "istio-system"
    trust_domain    = "lab.local"
    mtls_mode       = "STRICT"
  }

  assert {
    condition     = strcontains(helm_release.mesh_security.values[0], "STRICT") && strcontains(helm_release.mesh_security.values[0], "lab.local") && strcontains(helm_release.mesh_security.values[0], "X25519MLKEM768")
    error_message = "mesh-security must enforce STRICT mTLS with trustDomain=lab.local and X25519MLKEM768 PQC curves."
  }

  assert {
    condition     = output.mtls_mode == "STRICT" && output.trust_domain == "lab.local"
    error_message = "Unexpected mesh-security outputs."
  }
}

run "rejects_invalid_mtls_mode" {
  command = plan

  variables {
    mtls_mode = "DISABLE"
  }

  expect_failures = [var.mtls_mode]
}

run "rejects_invalid_pqc_mode" {
  command = plan

  variables {
    pqc_mode = "legacy"
  }

  expect_failures = [var.pqc_mode]
}
