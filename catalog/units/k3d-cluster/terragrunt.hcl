include "root" {
  path   = find_in_parent_folders("root.hcl")
  expose = true
}

terraform {
  source = "${include.root.locals.repo_root}/modules/k3d-cluster"
}

inputs = {
  cluster_name    = values.cluster_name
  k3s_image       = values.k3s_image
  servers         = values.servers
  agents          = values.agents
  http_port       = values.http_port
  https_port      = values.https_port
  api_port        = values.api_port
  disable_traefik = values.disable_traefik
  state_dir       = "${include.root.locals.repo_root}/.state"
}
