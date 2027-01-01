mock_provider "local" {}

run "renders_k3d_config_with_traefik_disabled" {
  command = plan

  variables {
    cluster_name    = "local"
    servers         = 1
    agents          = 2
    http_port       = 8080
    https_port      = 8443
    api_port        = 6550
    state_dir       = "/tmp/lab-state"
    disable_traefik = true
  }

  assert {
    condition     = output.cluster_name == "local"
    error_message = "Expected cluster_name output to be 'local'."
  }

  assert {
    condition     = output.kubeconfig_path == "/tmp/lab-state/kubeconfig-local.yaml"
    error_message = "Unexpected kubeconfig_path output."
  }

  assert {
    condition     = strcontains(local_file.k3d_config.content, "--disable=traefik")
    error_message = "Expected rendered k3d config to disable bundled Traefik."
  }

  assert {
    condition     = strcontains(local_file.k3d_config.content, "8080:80")
    error_message = "Expected rendered k3d config to forward port 8080 to 80."
  }

  assert {
    condition     = strcontains(local_file.k3d_config.content, "KubeletInUserNamespace=true")
    error_message = "Expected rendered k3d config to enable KubeletInUserNamespace for rootless Docker."
  }

  assert {
    condition     = strcontains(local_file.k3d_config.content, "--kube-proxy-arg=masquerade-all=true")
    error_message = "Expected rendered k3d config to enable kube-proxy masquerade-all for rootless Docker."
  }
}

run "allows_enabling_traefik_when_requested" {
  command = plan

  variables {
    cluster_name    = "dev"
    state_dir       = "/tmp/lab-state"
    disable_traefik = false
  }

  assert {
    condition     = !strcontains(local_file.k3d_config.content, "--disable=traefik")
    error_message = "Expected --disable=traefik to be omitted when disable_traefik is false."
  }
}

run "rejects_even_server_count" {
  command = plan

  variables {
    cluster_name = "local"
    servers      = 2
    state_dir    = "/tmp/lab-state"
  }

  expect_failures = [var.servers]
}

run "rejects_invalid_cluster_name" {
  command = plan

  variables {
    cluster_name = "Invalid_Cluster"
    state_dir    = "/tmp/lab-state"
  }

  expect_failures = [var.cluster_name]
}
