locals {
  cluster_name  = "local"
  domain        = "lab.localhost"
  trust_domain  = "lab.local"
  istio_version = "1.32.2"
  mesh_mode     = "sidecar"
  pqc_mode      = "hybrid"
}

unit "cluster" {
  source = "../../catalog/units/k3d-cluster"
  path   = "00-cluster"

  values = {
    cluster_name    = local.cluster_name
    k3s_image       = "rancher/k3s:v1.37.4-k3s1"
    servers         = 1
    agents          = 2
    http_port       = 8080
    https_port      = 8443
    api_port        = 6550
    disable_traefik = true
  }
}

unit "gateway_api" {
  source = "../../catalog/units/gateway-api-crds"
  path   = "10-gateway-api"

  values = {
    cluster_path        = "../00-cluster"
    gateway_api_version = "v1.7.1"
    channel             = "standard"
  }
}

unit "spire" {
  source = "../../catalog/units/spire"
  path   = "15-spire"

  values = {
    cluster_path     = "../00-cluster"
    gateway_api_path = "../10-gateway-api"
    trust_domain     = local.trust_domain
    enable_tornjak   = true
    domain           = local.domain
    ca_key_type      = "ec-p384"
    svid_key_type    = "ec-p384"
    persistence_type = "pvc"
  }
}

unit "istio_ambient" {
  source = "../../catalog/units/istio-ambient"
  path   = "20-istio-ambient"

  values = {
    cluster_path                = "../00-cluster"
    gateway_api_path            = "../10-gateway-api"
    spire_path                  = "../15-spire"
    istio_version               = local.istio_version
    mesh_mode                   = local.mesh_mode
    enable_spire                = true
    namespace                   = "istio-system"
    platform                    = "k3d"
    domain                      = local.domain
    gateway_name                = "istio-ingress"
    tempo_otlp_service          = "tempo.observability.svc.cluster.local"
    tempo_otlp_port             = 4317
    tracing_sampling_percentage = 100
    pqc_mode                    = local.pqc_mode
    enable_https                = true
  }
}

unit "observability" {
  source = "../../catalog/units/observability"
  path   = "30-observability"

  values = {
    cluster_path             = "../00-cluster"
    istio_path               = "../20-istio-ambient"
    namespace                = "observability"
    enable_sidecar_injection = true
  }
}

unit "trivy_operator" {
  source = "../../catalog/units/trivy-operator"
  path   = "35-trivy-operator"

  values = {
    cluster_path               = "../00-cluster"
    observability_path         = "../30-observability"
    namespace                  = "trivy-system"
    target_namespaces          = "demo-app,headlamp,argocd,observability,istio-system,spire-server"
    scan_jobs_concurrent_limit = 3
    enable_service_monitor     = true
  }
}

unit "kiali" {
  source = "../../catalog/units/kiali"
  path   = "40-kiali"

  values = {
    cluster_path             = "../00-cluster"
    istio_path               = "../20-istio-ambient"
    observability_path       = "../30-observability"
    enable_sidecar_injection = true
  }
}

unit "headlamp" {
  source = "../../catalog/units/headlamp"
  path   = "45-headlamp"

  values = {
    cluster_path                 = "../00-cluster"
    istio_path                   = "../20-istio-ambient"
    namespace                    = "headlamp"
    admin_service_account_name   = "headlamp-admin"
    create_admin_service_account = true
    enable_sidecar_injection     = true
  }
}

unit "argocd" {
  source = "../../catalog/units/argocd"
  path   = "46-argocd"

  values = {
    cluster_path             = "../00-cluster"
    istio_path               = "../20-istio-ambient"
    observability_path       = "../30-observability"
    namespace                = "argocd"
    enable_metrics           = true
    enable_sidecar_injection = true
  }
}

unit "demo_app" {
  source = "../../catalog/units/demo-app"
  path   = "50-demo-app"

  values = {
    cluster_path       = "../00-cluster"
    istio_path         = "../20-istio-ambient"
    observability_path = "../30-observability"
    namespace          = "demo-app"
    mesh_mode          = local.mesh_mode
    waypoint_name      = "waypoint"
    bookinfo_image_tag = "1.20.3"
    enable_loadgen     = true
  }
}

unit "mesh_security" {
  source = "../../catalog/units/mesh-security"
  path   = "60-mesh-security"

  values = {
    cluster_path       = "../00-cluster"
    istio_path         = "../20-istio-ambient"
    observability_path = "../30-observability"
    headlamp_path      = "../45-headlamp"
    argocd_path        = "../46-argocd"
    demo_app_path      = "../50-demo-app"
    trust_domain       = local.trust_domain
    mtls_mode          = "STRICT"
    pqc_mode           = local.pqc_mode
  }
}
