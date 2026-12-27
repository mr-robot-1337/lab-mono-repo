locals {
  cluster_name  = "local"
  domain        = "lab.localhost"
  istio_version = "1.32.2"
}

unit "cluster" {
  source = "../../catalog/units/k3d-cluster"
  path   = "00-cluster"

  values = {
    cluster_name    = local.cluster_name
    k3s_image       = "rancher/k3s:v1.31.6-k3s1"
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

unit "istio_ambient" {
  source = "../../catalog/units/istio-ambient"
  path   = "20-istio-ambient"

  values = {
    cluster_path                = "../00-cluster"
    gateway_api_path            = "../10-gateway-api"
    istio_version               = local.istio_version
    namespace                   = "istio-system"
    platform                    = "k3d"
    domain                      = local.domain
    gateway_name                = "istio-ingress"
    tempo_otlp_service          = "tempo.observability.svc.cluster.local"
    tempo_otlp_port             = 4317
    tracing_sampling_percentage = 100
  }
}

unit "observability" {
  source = "../../catalog/units/observability"
  path   = "30-observability"

  values = {
    cluster_path           = "../00-cluster"
    istio_path             = "../20-istio-ambient"
    namespace              = "observability"
    grafana_admin_password = "lab-admin"
  }
}

unit "kiali" {
  source = "../../catalog/units/kiali"
  path   = "40-kiali"

  values = {
    cluster_path       = "../00-cluster"
    istio_path         = "../20-istio-ambient"
    observability_path = "../30-observability"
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
  }
}

unit "argocd" {
  source = "../../catalog/units/argocd"
  path   = "46-argocd"

  values = {
    cluster_path       = "../00-cluster"
    istio_path         = "../20-istio-ambient"
    observability_path = "../30-observability"
    namespace          = "argocd"
    enable_metrics     = true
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
    waypoint_name      = "waypoint"
    bookinfo_image_tag = "1.20.3"
    enable_loadgen     = true
  }
}
