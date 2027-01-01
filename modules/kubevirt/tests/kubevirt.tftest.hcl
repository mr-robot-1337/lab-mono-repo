mock_provider "kubernetes" {}
mock_provider "helm" {}

run "deploys_kubevirt_with_hardware_kvm_cdi_ui_and_demo_vm" {
  command = plan

  variables {
    kubeconfig_path = "/tmp/mock-kubeconfig-kvm.yaml"
    server_ip       = "192.168.124.11"
    use_emulation   = false
    enable_cdi      = true
    enable_ui       = true
    ui_node_port    = 30080
    enable_demo_vm  = true
  }

  assert {
    condition     = kubernetes_namespace_v1.vms.metadata[0].name == "vms"
    error_message = "Expected vms namespace to be created."
  }

  assert {
    condition     = length(terraform_data.cdi) == 1 && length(terraform_data.kubevirt_manager) == 1
    error_message = "Expected CDI and KubeVirt Manager to be enabled by default."
  }

  assert {
    condition     = strcontains(local.kubevirt_patch, "\"useEmulation\":false") && strcontains(local.kubevirt_patch, "LiveMigration")
    error_message = "KubeVirt CR patch must disable software emulation and enable LiveMigration."
  }

  assert {
    condition     = output.ui_direct_url == "http://192.168.124.11:30080"
    error_message = "Expected direct UI URL http://192.168.124.11:30080."
  }

  assert {
    condition     = helm_release.kubevirt_workloads.atomic == true && helm_release.kubevirt_workloads.cleanup_on_fail == true
    error_message = "Expected kubevirt-workloads Helm release to enable atomic and cleanup_on_fail for clean retries."
  }
}

run "rejects_invalid_kubevirt_version" {
  command = plan

  variables {
    kubeconfig_path  = "/tmp/mock-kubeconfig-kvm.yaml"
    kubevirt_version = "1.10.0"
  }

  expect_failures = [
    var.kubevirt_version,
  ]
}

run "rejects_out_of_range_nodeport" {
  command = plan

  variables {
    kubeconfig_path = "/tmp/mock-kubeconfig-kvm.yaml"
    ui_node_port    = 8080
  }

  expect_failures = [
    var.ui_node_port,
  ]
}
