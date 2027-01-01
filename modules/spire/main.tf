locals {
  spire_repo       = "https://spiffe.github.io/helm-charts-hardened/"
  tornjak_host     = "tornjak.${var.domain}"
  tornjak_api_host = "tornjak-api.${var.domain}"
  tornjak_api_url  = "http://${local.tornjak_api_host}:${var.http_port}"
}

resource "kubernetes_namespace_v1" "spire_server" {
  metadata {
    name = var.server_namespace
    labels = {
      "pod-security.kubernetes.io/enforce" = "restricted"
      "pod-security.kubernetes.io/audit"   = "restricted"
      "pod-security.kubernetes.io/warn"    = "restricted"
    }
  }
}

resource "kubernetes_namespace_v1" "spire_system" {
  metadata {
    name = var.system_namespace
    labels = {
      "pod-security.kubernetes.io/enforce" = "privileged"
      "pod-security.kubernetes.io/audit"   = "privileged"
      "pod-security.kubernetes.io/warn"    = "privileged"
    }
  }
}

resource "helm_release" "spire_crds" {
  name       = "spire-crds"
  repository = local.spire_repo
  chart      = "spire-crds"
  version    = var.spire_crds_version
  namespace  = kubernetes_namespace_v1.spire_server.metadata[0].name
  wait       = true
  timeout    = 300
}

resource "helm_release" "spire" {
  name       = "spire"
  repository = local.spire_repo
  chart      = "spire"
  version    = var.spire_version
  namespace  = kubernetes_namespace_v1.spire_server.metadata[0].name
  wait       = true
  timeout    = 600

  values = [
    yamlencode({
      global = {
        spire = {
          clusterName = var.cluster_name
          trustDomain = var.trust_domain
          namespaces = {
            create = false
          }
          caSubject = {
            country      = "US"
            organization = "Lab-SPIRE-CA"
            commonName   = var.trust_domain
          }
          recommendations = {
            enabled    = true
            prometheus = false
          }
        }
      }
      "spire-server" = {
        caKeyType  = var.ca_key_type
        jwtKeyType = startswith(var.ca_key_type, "ml-dsa") ? "ec-p384" : var.ca_key_type
        persistence = var.persistence_type == "pvc" ? {
          type = "pvc"
          size = "1Gi"
          } : {
          type = "emptyDir"
        }
        telemetry = {
          prometheus = {
            enabled = true
            port    = 9988
          }
        }
        controllerManager = {
          enabled = true
        }
        tornjak = {
          enabled = var.enable_tornjak
        }
      }
      "tornjak-frontend" = {
        enabled      = var.enable_tornjak
        apiServerURL = local.tornjak_api_url
        podSecurityContext = {
          seccompProfile = {
            type = "RuntimeDefault"
          }
        }
        securityContext = {
          allowPrivilegeEscalation = false
          runAsNonRoot             = true
          runAsUser                = 1000
          capabilities = {
            drop = ["ALL"]
          }
        }
        resources = {
          requests = {
            cpu    = "50m"
            memory = "128Mi"
          }
        }
      }
      "spire-agent" = {
        agentSVIDKeyType        = var.svid_key_type
        workloadX509SVIDKeyType = var.svid_key_type
        telemetry = {
          prometheus = {
            enabled = true
            port    = 9988
          }
        }
      }
      "spiffe-csi-driver" = {
        enabled = true
      }
      "spiffe-oidc-discovery-provider" = {
        enabled = false
      }
    })
  ]

  depends_on = [
    helm_release.spire_crds,
    kubernetes_namespace_v1.spire_system,
  ]
}

resource "helm_release" "spire_identities" {
  name      = "spire-identities"
  chart     = "${path.module}/charts/spire-identities"
  namespace = kubernetes_namespace_v1.spire_server.metadata[0].name
  wait      = true
  timeout   = 180

  values = [
    yamlencode({
      trustDomain    = var.trust_domain
      enableTornjak  = var.enable_tornjak
      istioNamespace = var.istio_namespace
      gatewayName    = var.gateway_name
      tornjakHost    = local.tornjak_host
      tornjakApiHost = local.tornjak_api_host
      chartHash      = sha1(join("", [for f in fileset("${path.module}/charts/spire-identities", "**") : filesha1("${path.module}/charts/spire-identities/${f}")]))
    })
  ]

  depends_on = [helm_release.spire]
}
