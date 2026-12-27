run "builds_standard_gateway_api_manifest_url" {
  command = plan

  variables {
    kubeconfig_path     = "/tmp/mock-kubeconfig.yaml"
    gateway_api_version = "v1.7.1"
    channel             = "standard"
  }

  assert {
    condition     = output.manifest_url == "https://github.com/kubernetes-sigs/gateway-api/releases/download/v1.7.1/standard-install.yaml"
    error_message = "Unexpected Gateway API standard manifest URL."
  }
}

run "supports_experimental_channel" {
  command = plan

  variables {
    kubeconfig_path     = "/tmp/mock-kubeconfig.yaml"
    gateway_api_version = "v1.7.1"
    channel             = "experimental"
  }

  assert {
    condition     = endswith(output.manifest_url, "/experimental-install.yaml")
    error_message = "Expected experimental-install.yaml URL."
  }
}

run "rejects_invalid_semver_version" {
  command = plan

  variables {
    kubeconfig_path     = "/tmp/mock-kubeconfig.yaml"
    gateway_api_version = "1.7.1"
  }

  expect_failures = [var.gateway_api_version]
}

run "rejects_unknown_channel" {
  command = plan

  variables {
    kubeconfig_path = "/tmp/mock-kubeconfig.yaml"
    channel         = "nightly"
  }

  expect_failures = [var.channel]
}
