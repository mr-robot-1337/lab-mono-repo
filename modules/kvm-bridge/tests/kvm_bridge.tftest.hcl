mock_provider "kubernetes" {
  alias = "kvm"
}

mock_provider "kubernetes" {
  alias = "k3d"
}

mock_provider "helm" {
  alias = "kvm"
}

mock_provider "helm" {
  alias = "k3d"
}

run "bridges_kvm_argocd_grafana_and_ui_to_k3d" {
  command = plan

  providers = {
    kubernetes.kvm = kubernetes.kvm
    kubernetes.k3d = kubernetes.k3d
    helm.kvm       = helm.kvm
    helm.k3d       = helm.k3d
  }

  variables {
    kvm_kubeconfig_path = "/tmp/mock-kubeconfig-kvm.yaml"
    k3d_kubeconfig_path = "/tmp/mock-kubeconfig-local.yaml"
    kvm_cluster_name    = "local-kvm"
    kvm_server_ip       = "192.168.124.11"
    kvm_gateway_ip      = "192.168.124.1"
    kvm_ui_node_port    = 30080
    k3d_http_port       = 8080
    domain              = "lab.localhost"
    trust_domain        = "lab.local"
  }

  assert {
    condition     = kubernetes_secret_v1.argocd_kvm_cluster.metadata[0].labels["argocd.argoproj.io/secret-type"] == "cluster"
    error_message = "Argo CD cluster secret must have argocd.argoproj.io/secret-type=cluster label."
  }

  assert {
    condition     = kubernetes_secret_v1.argocd_kvm_cluster.data["server"] == "https://192.168.124.11:6443"
    error_message = "Argo CD cluster secret must point to the KVM K3s API server."
  }

  assert {
    condition     = strcontains(helm_release.alloy_kvm.values[0], "http://prometheus-write.lab.localhost:8080/api/v1/write") && strcontains(helm_release.alloy_kvm.values[0], "192.168.124.1")
    error_message = "KVM Grafana Alloy must remote-write to k3d Prometheus via Istio Gateway with hostAliases."
  }

  assert {
    condition     = output.kubevirt_ui_gateway_url == "http://kubevirt.lab.localhost:8080"
    error_message = "Expected proxied KubeVirt Manager UI URL on port 8080."
  }
}
