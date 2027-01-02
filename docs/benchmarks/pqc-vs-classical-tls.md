# Post-Quantum TLS 1.3 (`X25519MLKEM768`) vs. Classical TLS 1.3 Benchmark

Live apples-to-apples performance benchmark comparing **NIST FIPS 203 Post-Quantum Hybrid TLS 1.3 (`X25519MLKEM768`)** against **Classical TLS 1.3 (`X25519` and NIST `P-384`)** directly against the running `live/local` (`k3d`) and `live/local-kvm` clusters.

Because the lab runs with `pqc_mode = "hybrid"`, all three key-exchange groups are served simultaneously by the exact same Envoy (`istio-ingress`) and Go (`k3s` API) listeners—eliminating cluster restarts, configuration drift, and warm-cache bias.

---

## Executive Summary

- **Single-connection latency overhead is negligible**: **`+0.05 ms` (+0.8%)** on cold Istio HTTPS Ingress handshakes (`6.53 ms` vs `6.48 ms`) and **`+0.10 ms` (+1.5%)** on full Bookinfo service-mesh requests.
- **Steady-state keep-alive traffic has ~0% PQC overhead**: Once the 1-RTT TLS 1.3 handshake derives session keys, both PQC and classical sessions use the exact same symmetric `AES-256-GCM` record cipher (`2.31 ms` vs `2.26 ms` mean across 99 reused requests).
- **PQC `X25519MLKEM768` is ~42% faster than classical NIST `P-384`**: On cold handshakes (`6.53 ms` vs `11.22 ms`) and **+14% higher throughput** under concurrent handshake load (`147.1` vs `128.8 req/s`), because AVX2-accelerated `ML-KEM-768` (`43–81 µs`) is significantly faster than `ECDH P-384` (`1,210 µs`).
- **Measured trade-offs**:
  - **Wire size**: **`+2,264 bytes` (+132%)** per fresh TLS 1.3 handshake (`3,982 B` total vs `1,718 B` for `X25519`).
  - **Peak fresh-handshake storm throughput (no keep-alive, 10 workers)**: **`-9.1%` RPS** (`147.1` vs `161.8 req/s`) compared to classical `X25519`.

---

## Test Environment

| Component | Version / Spec |
| :--- | :--- |
| **Host CPU** | Intel Core i7-10710U (6C/12T, AVX2, VT-x + Nested KVM) |
| **Host OS / Kernel** | openSUSE Tumbleweed (Linux `7.4.0-1-default`) |
| **Host Client Crypto** | OpenSSL `3.5.3` + `curl 8.23.0` |
| **Ingress / Mesh Proxy** | Istio `1.32.2` (Envoy / BoringSSL, `TLSv1.3`, ECDSA `P-384` wildcard cert) |
| **Identity Plane** | SPIRE `1.17.0` (`ec-p384` CA & workload X.509-SVIDs, `STRICT` mTLS) |
| **Kubernetes Control Plane** | K3s `v1.37.4+k3s1` (Go `crypto/tls` native `X25519MLKEM768`) on `k3d` (`:6550`) & `local-kvm` (`:6443`) |
| **Cryptographic Proof** | Envoy `envoy_listener_ssl_curves_*` (`0.0.0.0_443`) confirmed exact **`+604`** handshakes for each of `X25519MLKEM768`, `X25519`, and `P_384` (`3` warmup + `100` cold + `1` warm + `500` concurrent) |

---

## 1. Live Istio HTTPS Ingress (`:8443` → Grafana `/api/health`)

| Benchmark | PQC `X25519MLKEM768` | Classical `X25519` | Classical `P-384` | PQC vs `X25519` |
| :--- | ---: | ---: | ---: | ---: |
| **Wire Handshake Size** (Client TX + Server RX) | **3,982 B** (`1,506` + `2,476`) | **1,718 B** (`330` + `1,388`) | **1,847 B** (`395` + `1,452`) | **`+2,264 B` (+132%)** |
| **Cold TLS 1.3 Handshake** (`100x` seq: mean / p50 / p95 / p99) | **6.53** / 6.40 / 7.96 / 9.19 ms | **6.48** / 6.27 / 8.28 / 11.09 ms | **11.22** / 10.68 / 17.56 / 21.56 ms | **`+0.05 ms` (+0.8%)** |
| **Cold Total Request** (`100x` seq: mean / p50 / p95) | **8.80** / 8.54 / 10.71 ms | **8.88** / 8.52 / 11.74 ms | **13.71** / 13.14 / 20.81 ms | **`-0.08 ms` (~0%)** |
| **Warm Keep-Alive** (`99` reused reqs on `1` TLS session: mean / p50 / p95) | **2.31** / 2.12 / 3.55 ms | **2.26** / 2.10 / 3.16 ms | **1.91** / 1.85 / 2.69 ms | **`+0.05 ms` (~0%)** |
| **Concurrent Storm** (`500` fresh handshakes @ `10` workers) | **147.1 req/s** (`26.7 ms` TLS mean, `61.0 ms` p99) | **161.8 req/s** (`23.2 ms` TLS mean, `39.7 ms` p99) | **128.8 req/s** (`36.5 ms` TLS mean, `72.2 ms` p99) | **`-9.1%` RPS** (`+3.5 ms` TLS) |

---

## 2. Full Mesh App & K3s Control-Plane APIs (`50x` Cold Handshakes Each)

| Target | Metric | PQC `X25519MLKEM768` | Classical `X25519` | Delta |
| :--- | :--- | ---: | ---: | ---: |
| **Bookinfo E2E** (`https://app.lab.localhost:8443/productpage`) | TLS handshake (mean / p50 / p95) | **7.15** / 6.89 / 9.02 ms | **7.05** / 6.52 / 10.66 ms | **`+0.10 ms` (+1.5%)** |
| **Bookinfo E2E** (Ingress → SPIRE mTLS mesh → app) | Total HTTP (mean / p50 / p95) | **27.99** / 27.40 / 39.46 ms | **27.01** / 27.02 / 35.60 ms | **`+0.98 ms` (+3.6%)** |
| **k3d K3s API** (`127.0.0.1:6550/version`, Go `crypto/tls`) | TLS handshake (mean / p50 / p95) | **4.17** / 3.92 / 5.51 ms | **3.57** / 3.44 / 4.75 ms | **`+0.60 ms` (+16.7%)** |
| **KVM K3s API** (`192.168.124.11:6443/version`, Go `crypto/tls`) | TLS handshake (mean / p50 / p95) | **3.64** / 3.61 / 4.58 ms | **3.45** / 3.28 / 4.84 ms | **`+0.19 ms` (+5.6%)** |

---

## 3. Host CPU Cryptographic Primitives (`openssl speed`, Single Thread)

| Primitive | Keygen | Encaps / Sign | Decaps / Verify | Throughput (ops/s) |
| :--- | ---: | ---: | ---: | :--- |
| **`ML-KEM-768`** (pure FIPS 203 KEM) | 81 µs | 43 µs | 66 µs | 12,311 keygen/s · 23,478 encaps/s · 15,212 decaps/s |
| **`X25519MLKEM768`** (PQC hybrid KEM) | 136 µs | 204 µs | 122 µs | 7,361 keygen/s · 4,905 encaps/s · 8,206 decaps/s |
| **`X25519`** (classical ECDH) | — | ~42 µs | — | 23,999 ops/s |
| **`P-384` ECDH** (classical NIST) | — | 1,210 µs | — | 826 ops/s |
| **`P-384` ECDSA** (Ingress & SPIRE SVID cert sig) | — | 1,605 µs (sign) | 1,067 µs (verify) | 623 sign/s · 937 verify/s |

---

## Technical Analysis

1. **Why cold latency is nearly identical between `X25519MLKEM768` and `X25519`**:
   Every TLS 1.3 handshake signs and verifies the server's `ECDSA P-384` certificate (`~1.61 ms` sign + `~1.07 ms` verify = `~2.68 ms`), plus TCP setup, container networking, and Envoy proxy scheduling. Adding `ML-KEM-768` keygen/encaps/decaps (`~0.35–0.46 ms` total across client and server) is small compared to certificate signing and I/O—and **~5× cheaper than classical `ECDH P-384`** (`2.42 ms` across both sides).
2. **Why steady-state throughput has ~0% PQC overhead**:
   `X25519MLKEM768` is only used during the 1-RTT TLS 1.3 key-exchange handshake. Once symmetric traffic keys are derived, HTTP/2 streams, Envoy east-west mTLS connection pools, and Prometheus remote-write streams use standard hardware-accelerated `AES-256-GCM`.
3. **Wire size & MTU considerations**:
   - `ClientHello` grows by **`+1,176 B`** (`1,506 B` vs `330 B`, carrying the `1,184 B` `ML-KEM-768` encapsulation key + `32 B` `X25519` share).
   - `ServerHello` grows by **`+1,088 B`** (`2,476 B` vs `1,388 B`, carrying the `1,088 B` `ML-KEM-768` ciphertext + `32 B` `X25519` share).
   - On LAN/loopback or clusters with standard TCP `initcwnd` (`10` MSS ≈ `14.6 KB`), this stays within 1 RTT. On constrained or lossy WAN links with small MTUs, the `ClientHello` spans 2 TCP segments instead of 1.
4. **Why concurrent handshake storms see `-9.1%` RPS**:
   Under `10` parallel threads forcing `500` brand-new handshakes with `--no-keepalive` and `Connection: close`, CPU saturation on the single-replica `istio-ingress` Envoy pod amplifies the extra `~0.20 ms` server-side `X25519MLKEM768` encapsulation and larger packet copies. In production meshes using HTTP/2 and Envoy connection pooling, this worst-case handshake storm does not occur during normal steady-state traffic.

---

## Reproducing This Benchmark

Ensure the lab is running (`make up`, and optionally `make kvm-up`) with OpenSSL `3.5+` and `curl` supporting `--curves X25519MLKEM768`:

```bash
# Run the full benchmark suite (saves raw JSON to .state/pqc-bench-results.json)
make bench-pqc

# Quick run with fewer iterations, or skip the KVM K3s API check
python3 scripts/bench-pqc.py --cold-n 30 --concurrent-n 100 --api-n 20 --skip-kvm

# Emit raw JSON directly to stdout
python3 scripts/bench-pqc.py --json
```
