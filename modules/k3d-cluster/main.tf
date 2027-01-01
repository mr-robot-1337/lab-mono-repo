locals {
  config_path     = "${var.state_dir}/k3d-${var.cluster_name}.yaml"
  kubeconfig_path = "${var.state_dir}/kubeconfig-${var.cluster_name}.yaml"

  k3s_extra_args = concat(
    var.disable_traefik ? [
      {
        arg         = "--disable=traefik"
        nodeFilters = ["server:*"]
      }
    ] : [],
    var.enable_rootless_mode ? [
      {
        arg         = "--kubelet-arg=feature-gates=KubeletInUserNamespace=true"
        nodeFilters = ["server:*", "agent:*"]
      },
      {
        arg         = "--kube-proxy-arg=masquerade-all=true"
        nodeFilters = ["server:*", "agent:*"]
      }
    ] : []
  )

  k3d_config = {
    apiVersion = "k3d.io/v1alpha5"
    kind       = "Simple"
    metadata = {
      name = var.cluster_name
    }
    servers = var.servers
    agents  = var.agents
    image   = var.k3s_image
    kubeAPI = {
      hostIP   = "127.0.0.1"
      hostPort = tostring(var.api_port)
    }
    ports = [
      {
        port        = "${var.http_port}:80"
        nodeFilters = ["loadbalancer"]
      },
      {
        port        = "${var.https_port}:443"
        nodeFilters = ["loadbalancer"]
      }
    ]
    options = {
      k3s = {
        extraArgs = local.k3s_extra_args
      }
      kubeconfig = {
        updateDefaultKubeconfig = false
        switchCurrentContext    = false
      }
    }
  }
}

resource "local_file" "k3d_config" {
  filename = local.config_path
  content  = yamlencode(local.k3d_config)
}

resource "terraform_data" "k3d_cluster" {
  triggers_replace = [
    var.cluster_name,
    local_file.k3d_config.content_sha256,
  ]

  input = {
    cluster_name    = var.cluster_name
    config_path     = local.config_path
    kubeconfig_path = local.kubeconfig_path
  }

  provisioner "local-exec" {
    interpreter = ["/usr/bin/env", "bash", "-c"]
    command     = <<-EOT
      set -euo pipefail
      export PATH="$HOME/.local/bin:$PATH"
      if [[ -z "$${DOCKER_HOST:-}" && -S "/run/user/$(id -u)/docker.sock" ]]; then
        export DOCKER_HOST="unix:///run/user/$(id -u)/docker.sock"
      fi
      if [[ "$${DOCKER_HOST:-}" == *"/run/user/"* ]]; then
        CTRL_FILE="/sys/fs/cgroup/user.slice/user-$(id -u).slice/user@$(id -u).service/cgroup.controllers"
        if [[ -r "$CTRL_FILE" ]] && ! grep -qw "cpu" "$CTRL_FILE"; then
          echo "ERROR: Rootless Docker requires cgroups v2 cpu/memory delegation (currently: $(cat "$CTRL_FILE"))." >&2
          echo "Run: sudo mkdir -p /etc/systemd/system/user@.service.d && printf '[Service]\nDelegate=cpu cpuset io memory pids\n' | sudo tee /etc/systemd/system/user@.service.d/delegate.conf && sudo systemctl daemon-reload" >&2
          exit 1
        fi
      fi
      mkdir -p "$(dirname "${self.input.kubeconfig_path}")"
      if k3d cluster list --no-headers | awk '{print $1}' | grep -qx "${self.input.cluster_name}"; then
        echo "k3d cluster ${self.input.cluster_name} already exists; refreshing kubeconfig."
      else
        k3d cluster create --config "${self.input.config_path}" --wait --timeout 180s
      fi
      k3d kubeconfig get "${self.input.cluster_name}" > "${self.input.kubeconfig_path}"
      chmod 600 "${self.input.kubeconfig_path}"
      kubectl --kubeconfig "${self.input.kubeconfig_path}" wait --for=condition=Ready nodes --all --timeout=180s
    EOT
  }

  provisioner "local-exec" {
    when        = destroy
    interpreter = ["/usr/bin/env", "bash", "-c"]
    command     = <<-EOT
      set -euo pipefail
      export PATH="$HOME/.local/bin:$PATH"
      if [[ -z "$${DOCKER_HOST:-}" && -S "/run/user/$(id -u)/docker.sock" ]]; then
        export DOCKER_HOST="unix:///run/user/$(id -u)/docker.sock"
      fi
      if k3d cluster list --no-headers 2>/dev/null | awk '{print $1}' | grep -qx "${self.input.cluster_name}"; then
        k3d cluster delete "${self.input.cluster_name}"
      fi
      rm -f "${self.input.kubeconfig_path}"
    EOT
  }
}
