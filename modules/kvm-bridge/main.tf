locals {
  grafana_repo     = "https://grafana.github.io/helm-charts"
  kubevirt_ui_host = "kubevirt.${var.domain}"
  prom_write_host  = "prometheus-write.${var.domain}"
  ca_cert_pem = (
    var.enable_pqc_https_remote_write && var.k3d_ingress_ca_cert_path != "" && fileexists(var.k3d_ingress_ca_cert_path)
  ) ? file(var.k3d_ingress_ca_cert_path) : ""
  use_https_remote_write = var.enable_pqc_https_remote_write && local.ca_cert_pem != ""
  prom_remote_write_url = local.use_https_remote_write ? (
    "https://${local.prom_write_host}:${var.k3d_https_port}/api/v1/write"
    ) : (
    "http://${local.prom_write_host}:${var.k3d_http_port}/api/v1/write"
  )
  prom_remote_write_tls = local.use_https_remote_write ? "        tls_config {\n          ca_file = \"/etc/alloy/ca/ca.crt\"\n        }\n" : ""

  alloy_kvm_config = <<-EOT
    discovery.kubernetes "kubevirt_pods" {
      role = "pod"
      namespaces {
        names = ["kubevirt", "cdi"]
      }
    }

    discovery.relabel "kubevirt_metrics" {
      targets = discovery.kubernetes.kubevirt_pods.targets

      rule {
        source_labels = ["__meta_kubernetes_pod_container_port_name"]
        regex         = "metrics"
        action        = "keep"
      }
      rule {
        source_labels = ["__meta_kubernetes_namespace"]
        target_label  = "namespace"
      }
      rule {
        source_labels = ["__meta_kubernetes_pod_name"]
        target_label  = "pod"
      }
      rule {
        source_labels = ["__meta_kubernetes_pod_label_kubevirt_io"]
        target_label  = "component"
      }
      rule {
        replacement  = "${var.kvm_cluster_name}"
        target_label = "cluster"
      }
    }

    prometheus.scrape "kubevirt" {
      targets         = discovery.relabel.kubevirt_metrics.output
      scheme          = "https"
      metrics_path    = "/metrics"
      scrape_interval = "15s"
      bearer_token_file = "/var/run/secrets/kubernetes.io/serviceaccount/token"
      tls_config {
        insecure_skip_verify = true
      }
      forward_to = [prometheus.remote_write.k3d_prometheus.receiver]
    }

    discovery.kubernetes "tetragon_pods" {
      role = "pod"
      namespaces {
        names = ["kube-system"]
      }
      selectors {
        role  = "pod"
        label = "app.kubernetes.io/name=tetragon"
      }
    }

    discovery.relabel "tetragon_metrics" {
      targets = discovery.kubernetes.tetragon_pods.targets

      rule {
        source_labels = ["__meta_kubernetes_pod_container_name"]
        regex         = "tetragon"
        action        = "keep"
      }
      rule {
        source_labels = ["__meta_kubernetes_pod_ip"]
        regex         = "(.+)"
        replacement   = "$1:2112"
        target_label  = "__address__"
      }
      rule {
        source_labels = ["__meta_kubernetes_pod_name"]
        target_label  = "pod"
      }
      rule {
        source_labels = ["__meta_kubernetes_pod_node_name"]
        target_label  = "node"
      }
      rule {
        replacement  = "${var.kvm_cluster_name}"
        target_label = "cluster"
      }
    }

    prometheus.scrape "tetragon" {
      targets         = discovery.relabel.tetragon_metrics.output
      scheme          = "http"
      metrics_path    = "/metrics"
      scrape_interval = "15s"
      forward_to      = [prometheus.remote_write.k3d_prometheus.receiver]
    }

    prometheus.remote_write "k3d_prometheus" {
      endpoint {
        url = "${local.prom_remote_write_url}"
${local.prom_remote_write_tls}      }
    }
  EOT
}

# 1. Provision Argo CD management ServiceAccount + long-lived token on the KVM cluster
resource "kubernetes_service_account_v1" "argocd_manager" {
  provider = kubernetes.kvm

  metadata {
    name      = "argocd-manager"
    namespace = "kube-system"
  }
}

resource "kubernetes_cluster_role_binding_v1" "argocd_manager" {
  provider = kubernetes.kvm

  metadata {
    name = "argocd-manager-cluster-admin"
  }

  role_ref {
    api_group = "rbac.authorization.k8s.io"
    kind      = "ClusterRole"
    name      = "cluster-admin"
  }

  subject {
    kind      = "ServiceAccount"
    name      = kubernetes_service_account_v1.argocd_manager.metadata[0].name
    namespace = kubernetes_service_account_v1.argocd_manager.metadata[0].namespace
  }
}

resource "kubernetes_secret_v1" "argocd_manager_token" {
  provider = kubernetes.kvm

  metadata {
    name      = "argocd-manager-token"
    namespace = "kube-system"
    annotations = {
      "kubernetes.io/service-account.name" = kubernetes_service_account_v1.argocd_manager.metadata[0].name
    }
  }

  type                           = "kubernetes.io/service-account-token"
  wait_for_service_account_token = true

  depends_on = [kubernetes_cluster_role_binding_v1.argocd_manager]
}

# 2. Register the KVM cluster declaratively in k3d Argo CD
resource "kubernetes_secret_v1" "argocd_kvm_cluster" {
  provider = kubernetes.k3d

  metadata {
    name      = "cluster-${var.kvm_cluster_name}"
    namespace = var.argocd_namespace
    labels = {
      "argocd.argoproj.io/secret-type" = "cluster"
    }
  }

  data = {
    name   = var.kvm_cluster_name
    server = "https://${var.kvm_server_ip}:6443"
    config = jsonencode({
      bearerToken = lookup(kubernetes_secret_v1.argocd_manager_token.data, "token", "")
      tlsClientConfig = {
        insecure = false
        caData   = base64encode(lookup(kubernetes_secret_v1.argocd_manager_token.data, "ca.crt", ""))
      }
    })
  }
}

# 3. Expose KubeVirt Manager UI & Prometheus remote-write on k3d Istio Gateway + add Grafana dashboard
resource "helm_release" "kvm_bridge_k3d" {
  provider = helm.k3d

  name      = "kvm-bridge-k3d"
  chart     = "${path.module}/charts/kvm-bridge-k3d"
  namespace = var.observability_namespace
  wait      = true
  timeout   = 180

  values = [
    yamlencode({
      istioNamespace         = var.istio_namespace
      observabilityNamespace = var.observability_namespace
      gatewayName            = var.gateway_name
      trustDomain            = var.trust_domain
      kvmServerIp            = var.kvm_server_ip
      kvmUiNodePort          = var.kvm_ui_node_port
      kubevirtUiHost         = local.kubevirt_ui_host
      promWriteHost          = local.prom_write_host
      chartHash              = sha1(join("", [for f in fileset("${path.module}/charts/kvm-bridge-k3d", "**") : filesha1("${path.module}/charts/kvm-bridge-k3d/${f}")]))
    })
  ]
}

# 4. Deploy lightweight Grafana Alloy on the KVM cluster to scrape KubeVirt metrics and remote-write to k3d Prometheus
resource "kubernetes_namespace_v1" "kvm_monitoring" {
  provider = kubernetes.kvm

  metadata {
    name = "monitoring"
  }
}

resource "kubernetes_config_map_v1" "k3d_ingress_ca" {
  count    = local.use_https_remote_write ? 1 : 0
  provider = kubernetes.kvm

  metadata {
    name      = "k3d-ingress-ca"
    namespace = kubernetes_namespace_v1.kvm_monitoring.metadata[0].name
  }

  data = {
    "ca.crt" = local.ca_cert_pem
  }
}

resource "kubernetes_cluster_role_v1" "alloy_metrics" {
  provider = kubernetes.kvm

  metadata {
    name = "alloy-kubevirt-metrics"
  }

  rule {
    api_groups = [""]
    resources  = ["pods", "services", "endpoints", "nodes", "nodes/metrics"]
    verbs      = ["get", "list", "watch"]
  }

  rule {
    non_resource_urls = ["/metrics"]
    verbs             = ["get"]
  }
}

resource "kubernetes_cluster_role_binding_v1" "alloy_metrics" {
  provider = kubernetes.kvm

  metadata {
    name = "alloy-kubevirt-metrics"
  }

  role_ref {
    api_group = "rbac.authorization.k8s.io"
    kind      = "ClusterRole"
    name      = kubernetes_cluster_role_v1.alloy_metrics.metadata[0].name
  }

  subject {
    kind      = "ServiceAccount"
    name      = "alloy-kvm"
    namespace = kubernetes_namespace_v1.kvm_monitoring.metadata[0].name
  }
}

resource "helm_release" "alloy_kvm" {
  provider = helm.kvm

  name       = "alloy-kvm"
  repository = local.grafana_repo
  chart      = "alloy"
  version    = var.alloy_version
  namespace  = kubernetes_namespace_v1.kvm_monitoring.metadata[0].name
  wait       = true
  timeout    = 300

  values = [
    yamlencode({
      controller = {
        type     = "deployment"
        replicas = 1
        volumes = {
          extra = local.use_https_remote_write ? [
            {
              name = "k3d-ingress-ca"
              configMap = {
                name = "k3d-ingress-ca"
              }
            }
          ] : []
        }
      }
      rbac = {
        create = true
      }
      alloy = {
        configMap = {
          create  = true
          content = local.alloy_kvm_config
        }
        hostAliases = [
          {
            ip        = var.kvm_gateway_ip
            hostnames = [local.prom_write_host]
          }
        ]
        mounts = {
          extra = local.use_https_remote_write ? [
            {
              name      = "k3d-ingress-ca"
              mountPath = "/etc/alloy/ca"
              readOnly  = true
            }
          ] : []
        }
        resources = {
          requests = {
            cpu    = "50m"
            memory = "96Mi"
          }
        }
      }
    })
  ]

  depends_on = [
    helm_release.kvm_bridge_k3d,
    kubernetes_cluster_role_binding_v1.alloy_metrics,
    kubernetes_config_map_v1.k3d_ingress_ca,
  ]
}
