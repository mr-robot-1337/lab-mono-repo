mock_provider "kubernetes" {}
mock_provider "helm" {}
mock_provider "tls" {}
mock_provider "local" {}

run "configures_ambient_mode_and_k3d_platform" {
  command = plan

  variables {
    istio_version               = "1.32.2"
    mesh_mode                   = "ambient"
    enable_spire                = false
    namespace                   = "istio-system"
    platform                    = "k3d"
    domain                      = "lab.localhost"
    gateway_name                = "istio-ingress"
    tempo_otlp_service          = "tempo.observability.svc.cluster.local"
    tempo_otlp_port             = 4317
    tracing_sampling_percentage = 100
  }

  assert {
    condition     = kubernetes_namespace_v1.istio_system.metadata[0].name == "istio-system"
    error_message = "Expected istio-system namespace."
  }

  assert {
    condition     = helm_release.istio_base.version == "1.32.2" && helm_release.istio_cni[0].version == "1.32.2" && helm_release.istiod.version == "1.32.2" && helm_release.ztunnel[0].version == "1.32.2"
    error_message = "All Istio Ambient Helm charts must use the pinned istio_version."
  }

  assert {
    condition     = strcontains(helm_release.istio_cni[0].values[0], "\"profile\": \"ambient\"") || strcontains(helm_release.istio_cni[0].values[0], "profile: ambient")
    error_message = "istio-cni must be configured with profile=ambient."
  }

  assert {
    condition     = strcontains(helm_release.istio_cni[0].values[0], "k3d") && strcontains(helm_release.ztunnel[0].values[0], "k3d") && strcontains(helm_release.istio_cni[0].values[0], "/var/lib/rancher/k3s/data/cni")
    error_message = "istio-cni and ztunnel must set global.platform=k3d and K3s v1.32+ cniBinDir (/var/lib/rancher/k3s/data/cni)."
  }

  assert {
    condition     = strcontains(helm_release.istiod.values[0], "tempo.observability.svc.cluster.local")
    error_message = "istiod meshConfig must wire Tempo OTLP tracing provider."
  }

  assert {
    condition     = output.gateway_name == "istio-ingress" && output.domain == "lab.localhost"
    error_message = "Unexpected gateway_name or domain outputs."
  }
}

run "configures_sidecar_mode_with_spire_sds_csi" {
  command = plan

  variables {
    istio_version = "1.32.2"
    mesh_mode     = "sidecar"
    enable_spire  = true
    trust_domain  = "lab.local"
    platform      = "k3d"
  }

  assert {
    condition     = length(helm_release.istio_cni) == 0 && length(helm_release.ztunnel) == 0
    error_message = "Sidecar mode must not install Ambient istio-cni or ztunnel charts."
  }

  assert {
    condition     = strcontains(helm_release.istiod.values[0], "csi.spiffe.io") && strcontains(helm_release.istiod.values[0], "lab.local") && strcontains(helm_release.istiod.values[0], "X25519MLKEM768") && strcontains(helm_release.istiod.values[0], "TLSV1_3") && strcontains(helm_release.istiod.values[0], "distroless")
    error_message = "Sidecar+SPIRE mode must configure csi.spiffe.io, trustDomain=lab.local, TLSV1_3, X25519MLKEM768, and distroless variant."
  }

  assert {
    condition     = strcontains(helm_release.ingress_gateway.values[0], "enableSpire") && strcontains(helm_release.ingress_gateway.values[0], "enableHttps") && output.trust_domain == "lab.local" && output.mesh_mode == "sidecar" && output.pqc_mode == "hybrid"
    error_message = "Ingress gateway and outputs must reflect sidecar+SPIRE+HTTPS PQC configuration."
  }
}

run "rejects_invalid_platform" {
  command = plan

  variables {
    platform = "invalid-platform"
  }

  expect_failures = [var.platform]
}

run "rejects_out_of_range_tracing_sampling" {
  command = plan

  variables {
    tracing_sampling_percentage = 150
  }

  expect_failures = [var.tracing_sampling_percentage]
}

run "rejects_invalid_pqc_mode" {
  command = plan

  variables {
    pqc_mode = "quantum-magic"
  }

  expect_failures = [var.pqc_mode]
}
