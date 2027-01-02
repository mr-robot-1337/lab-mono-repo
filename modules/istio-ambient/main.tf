locals {
  istio_repo          = "oci://ghcr.io/istio/release/charts"
  is_ambient          = var.mesh_mode == "ambient"
  ingress_tls_secret  = "lab-ingress-tls"
  ingress_ca_cert_out = "${var.state_dir}/lab-ingress-ca.crt"

  pqc_ecdh_curves = (
    var.pqc_mode == "strict" ? ["X25519MLKEM768"] :
    var.pqc_mode == "hybrid" ? ["X25519MLKEM768", "X25519", "P-384"] :
    []
  )

  pqc_mesh_config = jsondecode(var.pqc_mode != "off" ? jsonencode({
    meshMTLS = {
      minProtocolVersion = "TLSV1_3"
    }
    tlsDefaults = {
      minProtocolVersion = "TLSV1_3"
      ecdhCurves         = local.pqc_ecdh_curves
    }
  }) : "{}")

  spire_injector_config = var.enable_spire ? {
    sidecarInjectorWebhook = {
      defaultTemplates = ["sidecar", "spire"]
      templates = {
        spire = <<-EOT
          metadata:
            labels:
              spiffe.io/spire-managed-identity: "true"
          spec:
            volumes:
              - name: workload-socket
                csi:
                  driver: "csi.spiffe.io"
                  readOnly: true
        EOT
      }
    }
  } : {}
}

resource "kubernetes_namespace_v1" "istio_system" {
  metadata {
    name = var.namespace
    labels = {
      "topology.istio.io/network" = "lab-network"
    }
  }
}

# Local ECDSA P-384 Lab Ingress CA + wildcard *.lab.localhost certificate for HTTPS (:8443) PQC TLS 1.3
resource "tls_private_key" "ingress_ca" {
  count       = var.enable_https ? 1 : 0
  algorithm   = "ECDSA"
  ecdsa_curve = "P384"
}

resource "tls_self_signed_cert" "ingress_ca" {
  count                 = var.enable_https ? 1 : 0
  private_key_pem       = tls_private_key.ingress_ca[0].private_key_pem
  is_ca_certificate     = true
  validity_period_hours = 8760

  subject {
    common_name  = "Lab Ingress PQC CA"
    organization = "Lab-Ingress-CA"
  }

  allowed_uses = [
    "cert_signing",
    "crl_signing",
    "digital_signature",
  ]
}

resource "local_file" "ingress_ca_cert" {
  count           = var.enable_https ? 1 : 0
  filename        = local.ingress_ca_cert_out
  content         = tls_self_signed_cert.ingress_ca[0].cert_pem
  file_permission = "0644"
}

resource "tls_private_key" "ingress_leaf" {
  count       = var.enable_https ? 1 : 0
  algorithm   = "ECDSA"
  ecdsa_curve = "P384"
}

resource "tls_cert_request" "ingress_leaf" {
  count           = var.enable_https ? 1 : 0
  private_key_pem = tls_private_key.ingress_leaf[0].private_key_pem

  subject {
    common_name  = "*.${var.domain}"
    organization = "Lab-Ingress"
  }

  dns_names = [
    "*.${var.domain}",
    var.domain,
  ]
}

resource "tls_locally_signed_cert" "ingress_leaf" {
  count                 = var.enable_https ? 1 : 0
  cert_request_pem      = tls_cert_request.ingress_leaf[0].cert_request_pem
  ca_private_key_pem    = tls_private_key.ingress_ca[0].private_key_pem
  ca_cert_pem           = tls_self_signed_cert.ingress_ca[0].cert_pem
  validity_period_hours = 8760

  allowed_uses = [
    "key_encipherment",
    "digital_signature",
    "server_auth",
  ]
}

resource "kubernetes_secret_v1" "ingress_tls" {
  count = var.enable_https ? 1 : 0

  metadata {
    name      = local.ingress_tls_secret
    namespace = kubernetes_namespace_v1.istio_system.metadata[0].name
  }

  type = "kubernetes.io/tls"

  data = {
    "tls.crt" = "${tls_locally_signed_cert.ingress_leaf[0].cert_pem}${tls_self_signed_cert.ingress_ca[0].cert_pem}"
    "tls.key" = tls_private_key.ingress_leaf[0].private_key_pem
  }
}

resource "helm_release" "istio_base" {
  name       = "istio-base"
  repository = local.istio_repo
  chart      = "base"
  version    = var.istio_version
  namespace  = kubernetes_namespace_v1.istio_system.metadata[0].name
  wait       = true
  timeout    = 300

  values = [
    yamlencode({
      defaultRevision = "default"
    })
  ]
}

resource "helm_release" "istio_cni" {
  count      = local.is_ambient ? 1 : 0
  name       = "istio-cni"
  repository = local.istio_repo
  chart      = "cni"
  version    = var.istio_version
  namespace  = kubernetes_namespace_v1.istio_system.metadata[0].name
  wait       = true
  timeout    = 300

  values = [
    yamlencode({
      profile = "ambient"
      global = {
        platform = var.platform
      }
      cni = {
        cniBinDir  = var.cni_bin_dir
        cniConfDir = var.cni_conf_dir
      }
    })
  ]

  depends_on = [helm_release.istio_base]
}

resource "helm_release" "istiod" {
  name       = "istiod"
  repository = local.istio_repo
  chart      = "istiod"
  version    = var.istio_version
  namespace  = kubernetes_namespace_v1.istio_system.metadata[0].name
  wait       = true
  timeout    = 300

  values = [
    yamlencode(merge(
      local.is_ambient ? { profile = "ambient" } : {},
      local.spire_injector_config,
      {
        global = {
          platform    = var.platform
          trustDomain = var.trust_domain
          variant     = var.image_variant
        }
        meshConfig = merge(
          {
            trustDomain       = var.trust_domain
            accessLogFile     = "/dev/stdout"
            accessLogEncoding = "JSON"
            enableTracing     = true
            defaultConfig = {
              tracing = {}
              proxyStatsMatcher = {
                inclusionRegexps = [
                  ".*ssl\\.curves\\..*",
                  ".*ssl\\.versions\\..*",
                  ".*ssl\\.ciphers\\..*",
                ]
              }
            }
            extensionProviders = [
              {
                name = "otel-tracing"
                opentelemetry = {
                  service = var.tempo_otlp_service
                  port    = var.tempo_otlp_port
                }
              }
            ]
          },
          local.pqc_mesh_config
        )
      }
    ))
  ]

  depends_on = [
    helm_release.istio_base,
    helm_release.istio_cni,
  ]
}

resource "helm_release" "ztunnel" {
  count      = local.is_ambient ? 1 : 0
  name       = "ztunnel"
  repository = local.istio_repo
  chart      = "ztunnel"
  version    = var.istio_version
  namespace  = kubernetes_namespace_v1.istio_system.metadata[0].name
  wait       = true
  timeout    = 300

  values = [
    yamlencode({
      profile = "ambient"
      global = {
        platform = var.platform
      }
    })
  ]

  depends_on = [helm_release.istiod]
}

resource "helm_release" "ingress_gateway" {
  name      = "istio-ingress-gateway"
  chart     = "${path.module}/charts/istio-ingress-gateway"
  namespace = kubernetes_namespace_v1.istio_system.metadata[0].name
  wait      = true
  timeout   = 300

  values = [
    yamlencode({
      gatewayName               = var.gateway_name
      domain                    = var.domain
      tracingSamplingPercentage = var.tracing_sampling_percentage
      enableSpire               = var.enable_spire
      enableHttps               = var.enable_https
      tlsSecretName             = local.ingress_tls_secret
      chartHash                 = sha1(join("", [for f in fileset("${path.module}/charts/istio-ingress-gateway", "**") : filesha1("${path.module}/charts/istio-ingress-gateway/${f}")]))
    })
  ]

  depends_on = [
    helm_release.istiod,
    helm_release.ztunnel,
    kubernetes_secret_v1.ingress_tls,
  ]
}
