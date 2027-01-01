locals {
  kubevirt_operator_url = "https://github.com/kubevirt/kubevirt/releases/download/${var.kubevirt_version}/kubevirt-operator.yaml"
  kubevirt_cr_url       = "https://github.com/kubevirt/kubevirt/releases/download/${var.kubevirt_version}/kubevirt-cr.yaml"
  cdi_operator_url      = "https://github.com/kubevirt/containerized-data-importer/releases/download/${var.cdi_version}/cdi-operator.yaml"
  cdi_cr_url            = "https://github.com/kubevirt/containerized-data-importer/releases/download/${var.cdi_version}/cdi-cr.yaml"
  kubevirt_manager_url  = "https://github.com/kubevirt-manager/kubevirt-manager/releases/download/${var.kubevirt_manager_version}/bundled-${var.kubevirt_manager_version}.yaml"

  kubevirt_patch = jsonencode({
    spec = {
      configuration = {
        developerConfiguration = {
          useEmulation = var.use_emulation
          featureGates = ["LiveMigration", "Snapshot", "HostDisk"]
        }
      }
    }
  })

  ui_direct_url = "http://${var.server_ip}:${var.ui_node_port}"
}

resource "terraform_data" "kubevirt" {
  triggers_replace = [
    var.kubeconfig_path,
    local.kubevirt_operator_url,
    local.kubevirt_cr_url,
    local.kubevirt_patch,
  ]

  input = {
    kubeconfig_path = var.kubeconfig_path
    operator_url    = local.kubevirt_operator_url
    cr_url          = local.kubevirt_cr_url
    patch_json      = local.kubevirt_patch
  }

  provisioner "local-exec" {
    interpreter = ["/usr/bin/env", "bash", "-c"]
    command     = <<-EOT
      set -euo pipefail
      export PATH="$HOME/.local/share/mise/shims:$HOME/.local/bin:$PATH"
      KC="${self.input.kubeconfig_path}"
      kubectl --kubeconfig "$KC" apply --server-side --force-conflicts -f "${self.input.operator_url}"
      kubectl --kubeconfig "$KC" wait --for=condition=Established crd/kubevirts.kubevirt.io --timeout=120s
      kubectl --kubeconfig "$KC" -n kubevirt rollout status deploy/virt-operator --timeout=240s
      kubectl --kubeconfig "$KC" apply --server-side --force-conflicts -f "${self.input.cr_url}"
      kubectl --kubeconfig "$KC" -n kubevirt patch kubevirt kubevirt --type=merge -p '${self.input.patch_json}'
      kubectl --kubeconfig "$KC" -n kubevirt wait --for=condition=Available kv/kubevirt --timeout=360s
      kubectl --kubeconfig "$KC" -n kubevirt rollout status deploy/virt-api --timeout=180s
      for i in $(seq 1 30); do
        if [[ -n "$(kubectl --kubeconfig "$KC" -n kubevirt get endpoints virt-api -o jsonpath='{.subsets[0].addresses[0].ip}' 2>/dev/null || true)" ]]; then
          break
        fi
        sleep 2
      done
    EOT
  }

  provisioner "local-exec" {
    when        = destroy
    interpreter = ["/usr/bin/env", "bash", "-c"]
    command     = <<-EOT
      set -euo pipefail
      export PATH="$HOME/.local/share/mise/shims:$HOME/.local/bin:$PATH"
      KC="${self.input.kubeconfig_path}"
      if [[ -f "$KC" ]]; then
        kubectl --kubeconfig "$KC" delete -f "${self.input.cr_url}" --ignore-not-found=true --timeout=120s || true
        kubectl --kubeconfig "$KC" delete -f "${self.input.operator_url}" --ignore-not-found=true --timeout=120s || true
      fi
    EOT
  }

  # Install CDI before KubeVirt so virt-api and virt-controller discover CDI
  # DataSource CRDs on first boot instead of triggering a simultaneous restart
  # ("reinit due to CDI api change") right before kubevirt-workloads installs.
  depends_on = [terraform_data.cdi]
}

resource "terraform_data" "cdi" {
  count = var.enable_cdi ? 1 : 0

  triggers_replace = [
    var.kubeconfig_path,
    local.cdi_operator_url,
    local.cdi_cr_url,
  ]

  input = {
    kubeconfig_path = var.kubeconfig_path
    operator_url    = local.cdi_operator_url
    cr_url          = local.cdi_cr_url
  }

  provisioner "local-exec" {
    interpreter = ["/usr/bin/env", "bash", "-c"]
    command     = <<-EOT
      set -euo pipefail
      export PATH="$HOME/.local/share/mise/shims:$HOME/.local/bin:$PATH"
      KC="${self.input.kubeconfig_path}"
      kubectl --kubeconfig "$KC" apply --server-side --force-conflicts -f "${self.input.operator_url}"
      kubectl --kubeconfig "$KC" wait --for=condition=Established crd/cdis.cdi.kubevirt.io --timeout=120s
      kubectl --kubeconfig "$KC" -n cdi rollout status deploy/cdi-operator --timeout=240s
      kubectl --kubeconfig "$KC" apply --server-side --force-conflicts -f "${self.input.cr_url}"
      kubectl --kubeconfig "$KC" -n cdi wait --for=condition=Available cdi/cdi --timeout=300s
    EOT
  }

  provisioner "local-exec" {
    when        = destroy
    interpreter = ["/usr/bin/env", "bash", "-c"]
    command     = <<-EOT
      set -euo pipefail
      export PATH="$HOME/.local/share/mise/shims:$HOME/.local/bin:$PATH"
      KC="${self.input.kubeconfig_path}"
      if [[ -f "$KC" ]]; then
        kubectl --kubeconfig "$KC" delete -f "${self.input.cr_url}" --ignore-not-found=true --timeout=120s || true
        kubectl --kubeconfig "$KC" delete -f "${self.input.operator_url}" --ignore-not-found=true --timeout=120s || true
      fi
    EOT
  }
}

resource "terraform_data" "kubevirt_manager" {
  count = var.enable_ui ? 1 : 0

  triggers_replace = [
    var.kubeconfig_path,
    local.kubevirt_manager_url,
  ]

  input = {
    kubeconfig_path = var.kubeconfig_path
    manifest_url    = local.kubevirt_manager_url
  }

  provisioner "local-exec" {
    interpreter = ["/usr/bin/env", "bash", "-c"]
    command     = <<-EOT
      set -euo pipefail
      export PATH="$HOME/.local/share/mise/shims:$HOME/.local/bin:$PATH"
      KC="${self.input.kubeconfig_path}"
      kubectl --kubeconfig "$KC" apply --server-side --force-conflicts -f "${self.input.manifest_url}"
      kubectl --kubeconfig "$KC" -n kubevirt-manager rollout status deploy/kubevirt-manager --timeout=240s
    EOT
  }

  provisioner "local-exec" {
    when        = destroy
    interpreter = ["/usr/bin/env", "bash", "-c"]
    command     = <<-EOT
      set -euo pipefail
      export PATH="$HOME/.local/share/mise/shims:$HOME/.local/bin:$PATH"
      KC="${self.input.kubeconfig_path}"
      if [[ -f "$KC" ]]; then
        kubectl --kubeconfig "$KC" delete -f "${self.input.manifest_url}" --ignore-not-found=true --timeout=120s || true
      fi
    EOT
  }

  depends_on = [terraform_data.kubevirt]
}

resource "kubernetes_namespace_v1" "vms" {
  metadata {
    name = var.vm_namespace
  }

  depends_on = [terraform_data.kubevirt]
}

resource "helm_release" "kubevirt_workloads" {
  name            = "kubevirt-workloads"
  chart           = "${path.module}/charts/kubevirt-workloads"
  namespace       = kubernetes_namespace_v1.vms.metadata[0].name
  wait            = true
  atomic          = true
  cleanup_on_fail = true
  timeout         = 300

  values = [
    yamlencode({
      enableDemoVm = var.enable_demo_vm
      demoVmName   = var.demo_vm_name
      demoVmImage  = var.demo_vm_image
      enableUi     = var.enable_ui
      uiNodePort   = var.ui_node_port
      chartHash    = sha1(join("", [for f in fileset("${path.module}/charts/kubevirt-workloads", "**") : filesha1("${path.module}/charts/kubevirt-workloads/${f}")]))
    })
  ]

  depends_on = [
    terraform_data.kubevirt,
    terraform_data.cdi,
    terraform_data.kubevirt_manager,
  ]
}
