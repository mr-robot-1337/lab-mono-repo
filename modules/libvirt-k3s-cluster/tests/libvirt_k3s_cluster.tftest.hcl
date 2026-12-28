mock_provider "libvirt" {}
mock_provider "local" {}
mock_provider "random" {}
mock_provider "tls" {}

override_resource {
  target          = tls_private_key.kvm_ssh
  override_during = plan
  values = {
    public_key_openssh  = "ssh-ed25519 MOCKKEY lab-unit-test"
    private_key_openssh = "mock-private-key"
  }
}

override_resource {
  target          = random_password.k3s_token
  override_during = plan
  values = {
    result = "mocktokenvalueforunittesting1234"
  }
}

run "creates_two_kvm_nodes_with_host_passthrough_and_static_ips" {
  command = plan

  variables {
    cluster_name          = "lab-kvm"
    k3s_version           = "v1.37.4+k3s1"
    node_count            = 2
    vcpu_per_node         = 4
    memory_mb_per_node    = 8192
    disk_size_gb          = 30
    network_subnet_prefix = "192.168.124"
    state_dir             = "/tmp/mock-kvm-state"
  }

  assert {
    condition     = length(libvirt_domain.node) == 2
    error_message = "Expected 2 libvirt VM domains for multi-node live migration."
  }

  assert {
    condition     = libvirt_domain.node["node-1"].cpu.mode == "host-passthrough" && libvirt_domain.node["node-2"].cpu.mode == "host-passthrough"
    error_message = "Both VM nodes must use host-passthrough CPU mode for Nested KVM."
  }

  assert {
    condition     = output.server_ip == "192.168.124.11" && output.gateway_ip == "192.168.124.1"
    error_message = "Expected static server IP 192.168.124.11 and gateway IP 192.168.124.1."
  }

  assert {
    condition     = strcontains(libvirt_cloudinit_disk.node["node-1"].user_data, "sh -s - server") && strcontains(libvirt_cloudinit_disk.node["node-2"].user_data, "sh -s - agent")
    error_message = "node-1 must bootstrap K3s server and node-2 must join as K3s agent."
  }
}

run "rejects_insufficient_memory_for_kubevirt" {
  command = plan

  variables {
    cluster_name       = "lab-kvm"
    memory_mb_per_node = 2048
    state_dir          = "/tmp/mock-kvm-state"
  }

  expect_failures = [
    var.memory_mb_per_node,
  ]
}

run "rejects_invalid_k3s_version" {
  command = plan

  variables {
    cluster_name = "lab-kvm"
    k3s_version  = "1.37.4"
    state_dir    = "/tmp/mock-kvm-state"
  }

  expect_failures = [
    var.k3s_version,
  ]
}
