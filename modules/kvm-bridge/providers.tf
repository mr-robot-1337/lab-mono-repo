provider "kubernetes" {
  alias       = "kvm"
  config_path = var.kvm_kubeconfig_path
}

provider "helm" {
  alias = "kvm"
  kubernetes = {
    config_path = var.kvm_kubeconfig_path
  }
}

provider "kubernetes" {
  alias       = "k3d"
  config_path = var.k3d_kubeconfig_path
}

provider "helm" {
  alias = "k3d"
  kubernetes = {
    config_path = var.k3d_kubeconfig_path
  }
}
