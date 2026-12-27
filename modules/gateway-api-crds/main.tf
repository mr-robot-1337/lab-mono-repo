locals {
  manifest_url = "https://github.com/kubernetes-sigs/gateway-api/releases/download/${var.gateway_api_version}/${var.channel}-install.yaml"
}

resource "terraform_data" "gateway_api_crds" {
  triggers_replace = [
    var.kubeconfig_path,
    local.manifest_url,
  ]

  input = {
    kubeconfig_path = var.kubeconfig_path
    manifest_url    = local.manifest_url
  }

  provisioner "local-exec" {
    interpreter = ["/usr/bin/env", "bash", "-c"]
    command     = <<-EOT
      set -euo pipefail
      export PATH="$HOME/.local/bin:$PATH"
      kubectl --kubeconfig "${self.input.kubeconfig_path}" apply --server-side -f "${self.input.manifest_url}"
      kubectl --kubeconfig "${self.input.kubeconfig_path}" wait --for=condition=Established crd/gateways.gateway.networking.k8s.io crd/httproutes.gateway.networking.k8s.io --timeout=120s
    EOT
  }

  provisioner "local-exec" {
    when        = destroy
    interpreter = ["/usr/bin/env", "bash", "-c"]
    command     = <<-EOT
      set -euo pipefail
      export PATH="$HOME/.local/bin:$PATH"
      if [[ -f "${self.input.kubeconfig_path}" ]]; then
        kubectl --kubeconfig "${self.input.kubeconfig_path}" delete -f "${self.input.manifest_url}" --ignore-not-found=true || true
      fi
    EOT
  }
}
