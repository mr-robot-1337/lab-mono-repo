# Post-Quantum Cryptography (PQC) Implementation Plan

A phased, verifiable roadmap to harden this **K3s + SPIFFE/SPIRE + Istio `STRICT` mTLS + Grafana LGTM + Hybrid KubeVirt** monorepo against **Harvest Now, Decrypt Later (HNDL)** attacks and advance workload identities toward **NIST FIPS 203 (`ML-KEM`)** and **FIPS 204 (`ML-DSA`)**.

---

## 1. Baseline & PQC Capabilities

| Layer / Component | Version in Lab | Baseline State | PQC Capability |
| :--- | :--- | :--- | :--- |
| **K3s API Servers (`k3d` & `local-kvm`)** | `v1.37.4+k3s1` (Go `1.26+`) | Negotiates `TLSv1.3` + `X25519MLKEM768` out of the box | Native Go `crypto/tls` `X25519MLKEM768` active |
| **Host Verification Tools** | `OpenSSL 3.5.3` + `curl 8.23.0` | Native PQC CLI verification | `X25519MLKEM768`, `SecP256r1MLKEM768`, `ML-KEM-512/768/1024`, `ML-DSA-44/65/87`, `SLH-DSA` |
| **Istio Ingress Gateway (`istio-ingress`)** | Istio / Envoy `1.32.2` | HTTP-only (`:80` → `:8080`) prior to this plan | HTTPS `:443` → `:8443` with **TLS 1.3 + `X25519MLKEM768`** via `meshConfig.tlsDefaults.ecdhCurves` |
| **East-West Mesh mTLS (Envoy Sidecars)** | Istio / Envoy `1.32.2` | Classical curves, TLS 1.2+ allowed | Enforced **TLS 1.3 + `X25519MLKEM768`** via `meshConfig.meshMTLS` + `EnvoyFilter` |
| **SPIRE CA & Workload X.509-SVIDs** | `spire-server:1.17.0` | `ec-p256` keys + `emptyDir` CA storage | `ec-p384` CNSA 2.0 baseline + `pvc` CA persistence + opt-in **FIPS 204 `ml-dsa-65`** key type support |
| **Hybrid KVM Bridge (`local-kvm` → `k3d`)** | Alloy `1.23` + Istio Gateway | HTTP remote-write on `:8080` | **HTTPS TLS 1.3 + `X25519MLKEM768`** remote-write on `:8443` trusting the lab ingress CA |

---

## 2. Target Architecture

```mermaid
flowchart LR
    CLIENT["Browser / curl 8.23 / OpenSSL 3.5.3"] -->|"HTTPS :8443<br/>TLS 1.3 + X25519MLKEM768"| GW["istio-ingress Gateway<br/>(Envoy 1.32.2 + SPIRE SDS)"]
    GW -->|"East-West STRICT mTLS<br/>TLS 1.3 + X25519MLKEM768<br/>SPIRE P-384 X.509 SVID"| MESH["Mesh Sidecars<br/>(Bookinfo, Grafana, Kiali, Argo CD, Headlamp)"]
    SPIRE["SPIRE 1.17.0 CA (PVC)<br/>(ECDSA P-384 / Opt-in ML-DSA-65)"] -.->|"csi.spiffe.io SDS"| GW
    SPIRE -.->|"csi.spiffe.io SDS"| MESH
    KVM["local-kvm Alloy<br/>(KubeVirt Metrics)"] -->|"HTTPS :8443<br/>TLS 1.3 + X25519MLKEM768"| GW
    MESH -.->|"envoy_ssl_curves_X25519MLKEM768"| PROM["Prometheus + Grafana<br/>PQC TLS Overview Dashboard"]
```

---

## 3. Phased Rollout

### Phase 1 — Hybrid Post-Quantum Key Exchange (`X25519MLKEM768`, FIPS 203)
- **Istio `meshConfig`** ([modules/istio-ambient/main.tf](../../modules/istio-ambient/main.tf)):
  - Add `pqc_mode` (`"off" | "hybrid" | "strict"`, default `"hybrid"`).
  - Enforce `meshMTLS.minProtocolVersion = "TLSV1_3"`, `tlsDefaults.minProtocolVersion = "TLSV1_3"`, and `tlsDefaults.ecdhCurves = ["X25519MLKEM768", "X25519", "P-384"]` (or `["X25519MLKEM768"]` in `"strict"` mode).
  - Enable Envoy TLS curve & version metrics via `defaultConfig.proxyStatsMatcher.inclusionRegexps`.
- **HTTPS `:8443` PQC Ingress Listener** ([modules/istio-ambient/charts/istio-ingress-gateway/templates/gateway.yaml](../../modules/istio-ambient/charts/istio-ingress-gateway/templates/gateway.yaml)):
  - Generate an ECDSA P-384 lab Ingress CA + wildcard `*.lab.localhost` TLS certificate stored in `istio-system/lab-ingress-tls` (public CA exported to `.state/lab-ingress-ca.crt`).
  - Expose HTTPS (`443` → host `8443`) alongside HTTP (`8080`) on `Gateway/istio-ingress`.
- **East-West Envoy Sidecar `EnvoyFilter`** ([modules/mesh-security](../../modules/mesh-security/charts/mesh-security/templates/pqc-mtls.yaml)):
  - Enforce `tls_minimum_protocol_version: TLSv1_3` and `ecdh_curves` (`X25519MLKEM768` preferred / required) across both `SIDECAR_INBOUND` and `SIDECAR_OUTBOUND` mTLS transport sockets.

### Phase 2 — SPIRE Cryptographic Agility (`ECDSA P-384` + PVC + Opt-In FIPS 204 `ML-DSA-65`)
- **Mesh-Wide Baseline** ([modules/spire/main.tf](../../modules/spire/main.tf)):
  - Upgrade SPIRE `caKeyType` from `ec-p256` to **`ec-p384`** (CNSA 2.0 transitional classical signature baseline, 100% compatible with Envoy BoringSSL).
  - Switch `spire-server.persistence.type` to **`pvc`** so the Root CA persists across restarts.
  - Expose `ca_key_type` supporting `ec-p256`, `ec-p384`, `rsa-2048`, `rsa-4096`, and opt-in FIPS 204 `ml-dsa-65` / `ml-dsa-87` testing.

### Phase 3 — Cross-Cluster PQC Transport (`local-kvm` → `k3d`) & Grafana PQC Observability
- **Encrypted Cross-Cluster Remote-Write** ([modules/kvm-bridge/main.tf](../../modules/kvm-bridge/main.tf)):
  - Upgrade `alloy-kvm` remote-write to `https://prometheus-write.lab.localhost:8443/api/v1/write` trusting `.state/lab-ingress-ca.crt`, negotiating **TLS 1.3 + `X25519MLKEM768`** between clusters.
- **Grafana PQC Dashboard** ([modules/observability/charts/observability-extras/templates/pqc-dashboard.yaml](../../modules/observability/charts/observability-extras/templates/pqc-dashboard.yaml)):
  - Add **`Post-Quantum TLS (X25519MLKEM768) & Crypto Agility Overview`** (`uid: pqc-tls-overview`) tracking live `X25519MLKEM768` vs classical handshakes, TLS 1.3 compliance %, and SPIRE SVID telemetry.

---

## 4. Verification Proofs
1. **`make test`**: All Terraform unit tests, Helm chart lints, both Terragrunt stacks, and Betterleaks pass.
2. **North-South HTTPS PQC Proof**: `openssl s_client -connect 127.0.0.1:8443 -servername app.lab.localhost -CAfile .state/lab-ingress-ca.crt -groups X25519MLKEM768 -brief` confirms `Protocol version: TLSv1.3` and `Negotiated TLS1.3 group: X25519MLKEM768`.
3. **East-West Mesh mTLS PQC Proof**: Envoy `/stats/prometheus` in `demo-app/productpage` and `istio-ingress` confirms `ssl_curves_X25519MLKEM768 > 0` and `TLSv1.2 == 0`.
4. **Control Plane PQC Proof**: Both `k3d` (`127.0.0.1:6550`) and `local-kvm` (`192.168.124.11:6443`) negotiate `X25519MLKEM768`.
5. **SPIRE P-384 SVID Proof**: `istioctl proxy-config secret` + `openssl x509 -text` confirms `ASN1 OID: secp384r1` (`P-384`) signed by `O=Lab-SPIRE-CA`.
6. **Cross-Cluster PQC & Grafana Proof**: `alloy-kvm` delivers `kubevirt_*` metrics over HTTPS `:8443`, and Grafana's `pqc-tls-overview` dashboard displays live `X25519MLKEM768` series.
