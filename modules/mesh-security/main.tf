locals {
  pqc_ecdh_curves = (
    var.pqc_mode == "strict" ? ["X25519MLKEM768"] :
    var.pqc_mode == "hybrid" ? ["X25519MLKEM768", "X25519", "P-384"] :
    []
  )
}

resource "helm_release" "mesh_security" {
  name      = "mesh-security"
  chart     = "${path.module}/charts/mesh-security"
  namespace = var.istio_namespace
  wait      = true
  timeout   = 180

  values = [
    yamlencode({
      istioNamespace         = var.istio_namespace
      trustDomain            = var.trust_domain
      mtlsMode               = var.mtls_mode
      gatewayServiceAccount  = var.gateway_sa
      observabilityNamespace = var.observability_namespace
      headlampNamespace      = var.headlamp_namespace
      argocdNamespace        = var.argocd_namespace
      demoAppNamespace       = var.demo_app_namespace
      pqcMode                = var.pqc_mode
      pqcEcdhCurves          = local.pqc_ecdh_curves
      chartHash              = sha1(join("", [for f in fileset("${path.module}/charts/mesh-security", "**") : filesha1("${path.module}/charts/mesh-security/${f}")]))
    })
  ]
}
