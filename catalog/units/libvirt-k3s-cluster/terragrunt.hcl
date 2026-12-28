include "root" {
  path   = find_in_parent_folders("root.hcl")
  expose = true
}

terraform {
  source = "${include.root.locals.repo_root}/modules/libvirt-k3s-cluster"
}

generate "libvirt_provider" {
  path      = "providers.tf"
  if_exists = "overwrite_terragrunt"
  contents  = <<-EOF
    provider "libvirt" {
      uri = fileexists("/var/run/libvirt/libvirt-sock") ? "qemu:///system" : "qemu:///system?socket=/var/run/libvirt/virtqemud-sock"
    }
  EOF
}

inputs = {
  cluster_name          = values.cluster_name
  k3s_version           = values.k3s_version
  node_count            = values.node_count
  vcpu_per_node         = values.vcpu_per_node
  memory_mb_per_node    = values.memory_mb_per_node
  disk_size_gb          = values.disk_size_gb
  base_image_url        = values.base_image_url
  pool_path             = values.pool_path
  network_subnet_prefix = values.network_subnet_prefix
  disable_traefik       = values.disable_traefik
  state_dir             = "${include.root.locals.repo_root}/.state"
}
