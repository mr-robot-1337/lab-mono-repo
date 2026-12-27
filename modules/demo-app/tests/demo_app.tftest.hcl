mock_provider "kubernetes" {}
mock_provider "helm" {}

run "enrolls_demo_namespace_in_ambient_and_waypoint" {
  command = plan

  variables {
    namespace          = "demo-app"
    istio_namespace    = "istio-system"
    gateway_name       = "istio-ingress"
    waypoint_name      = "waypoint"
    domain             = "lab.localhost"
    http_port          = 8080
    bookinfo_image_tag = "1.20.3"
    enable_loadgen     = true
  }

  assert {
    condition     = kubernetes_namespace_v1.demo_app.metadata[0].labels["istio.io/dataplane-mode"] == "ambient"
    error_message = "demo-app namespace must have istio.io/dataplane-mode=ambient label."
  }

  assert {
    condition     = kubernetes_namespace_v1.demo_app.metadata[0].labels["istio.io/use-waypoint"] == "waypoint"
    error_message = "demo-app namespace must attach the L7 waypoint proxy."
  }

  assert {
    condition     = strcontains(helm_release.demo_mesh_app.values[0], "app.lab.localhost")
    error_message = "demo-mesh-app Helm release must configure app.lab.localhost host."
  }

  assert {
    condition     = output.app_url == "http://app.lab.localhost:8080/productpage"
    error_message = "Unexpected app_url output."
  }
}

run "enrolls_demo_namespace_in_sidecar_injection_mode" {
  command = plan

  variables {
    namespace = "demo-app"
    mesh_mode = "sidecar"
  }

  assert {
    condition     = kubernetes_namespace_v1.demo_app.metadata[0].labels["istio-injection"] == "enabled"
    error_message = "Sidecar mode must label demo-app namespace with istio-injection=enabled."
  }

  assert {
    condition     = strcontains(helm_release.demo_mesh_app.values[0], "\"enableWaypoint\": false") || strcontains(helm_release.demo_mesh_app.values[0], "enableWaypoint: false")
    error_message = "Sidecar mode must disable the Ambient waypoint proxy."
  }
}
