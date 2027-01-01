# Lab Expansion Roadmap & Future Pillars Plan

This roadmap captures the next high-value platform engineering, DevSecOps, storage, and SRE capabilities to add to `lab-mono-repo` on top of the existing two-cluster stack (**`live/local`** rootless `k3d` + **`live/local-kvm`** 2-node libvirt Nested KVM KubeVirt).

---

## 1. Proposed Expansion Pillars

| Priority | Pillar / Track | Key Tools | Target Cluster(s) | Est. RAM | What It Unlocks / Teaches |
| :--- | :--- | :--- | :--- | :--- | :--- |
| **P1** | **CI/CD Automation** | GitHub Actions (`.github/workflows/ci.yml`) | GitHub CI | `0` (cloud runner) | Auto-runs `make test` (`terraform test`, `helm lint`, Terragrunt validate, Betterleaks, diagram check) on every PR & Renovate update |
| **P2** | **Policy & Supply Chain Security** | **Kyverno** + **Trivy Operator** | `k3d` (+ optional `local-kvm`) | `~512 MiB` | Admission guardrails (block `:latest`, require non-root, Cosign signature checks) + continuous CVE/SBOM metrics in Prometheus & Grafana |
| **P3** | **Runtime eBPF Security** | **Tetragon** or **Falco** | `local-kvm` (native kernel eBPF) | `~384 MiB` | Real-time syscall/runtime threat detection (`kubectl exec`, `/etc/shadow` reads, reverse shells) forwarded to Loki & Alertmanager |
| **P4** | **Secrets Management & PKI** | **OpenBao** + **External Secrets Operator (ESO)** + **cert-manager** | `k3d` | `~512 MiB` | Dynamic secrets, K8s/SPIFFE auth, automatic secret rotation, and automated TLS cert lifecycle on `istio-ingress` |
| **P5** | **Distributed RWX Storage (KVM)** | **Longhorn** | `local-kvm` | `~1 GiB` | Replicated RWX volumes across both KVM nodes — unlocks **live migration for persistent VMs** (Ubuntu / Windows Server 2025) + snapshots |
| **P6** | **Backup & Disaster Recovery** | **Velero** + **MinIO** (local S3) | `k3d` + `local-kvm` | `~384 MiB` | Namespace/PVC backup to local S3, full disaster-recovery wipe & restore drills |
| **P7** | **Chaos, Autoscaling & FinOps** | **Chaos Mesh** + **KEDA** + **OpenCost** | `k3d` | `~640 MiB` | Fault injection diagnosed in Kiali/Tempo/Loki, Prometheus-driven Istio RPS autoscaling, and live Kubernetes cost dashboards |
| **P8** | **Showcase Demo Apps (GitOps)** | **Hybrid `k3d` ↔ KVM VM App**, **Podinfo Canary**, **Online Boutique**, **OTel Demo** | `k3d` + `local-kvm` | `~0.6–4 GiB` | Multi-cluster Argo CD `ApplicationSet` (turns `local-kvm` green), Gateway API traffic splitting, Trace ↔ Log correlation, and 11-service gRPC SPIFFE mesh |

---

## 2. Detailed Implementation Notes by Track

### Track P1 — GitHub Actions CI (`.github/workflows/ci.yml`)
- Trigger on `pull_request` and `push` to `main`.
- Install pinned toolchain via `jdx/mise-action` (using `mise.toml` + `mise.lock` checksum verification).
- Run `make test` (formatting, 10 Helm charts, 33+ Terraform module unit tests, both Terragrunt stacks, Betterleaks secret scan, GitHub Mobile diagram check, and KVM preflight self-test).
- Enables automated verification on all **Mend Renovate** PRs and feature branches.

### Track P2 — Policy-as-Code & Vulnerability Scanning (`modules/security-posture/`)
- **Kyverno** (`catalog/units/kyverno`):
  - Start in `Audit` mode, then switch selected namespaces (`demo-app`) to `Enforce`.
  - Policies: disallow `:latest` tags, require `runAsNonRoot` / drop `ALL` capabilities, require CPU/memory requests, and verify Cosign signatures on demo images.
- **Trivy Operator** (`catalog/units/trivy-operator`):
  - Scans running workloads and exports `trivy_image_vulnerabilities` / `trivy_configaudit_reports` to Prometheus.
  - Provision a Grafana **Cluster Security Posture & CVE Dashboard** alongside the existing SPIRE & PQC dashboards.

### Track P3 — eBPF Runtime Security (`modules/ebpf-security/` on `local-kvm`)
- Deploy **Tetragon** (or **Falco** with modern eBPF driver) on `live/local-kvm`, where native Ubuntu 24.04 kernels expose full eBPF tracepoints without rootless Docker restrictions.
- Forward JSON security alerts via `alloy-kvm` into `k3d` **Loki** and configure an Alertmanager rule for critical events (e.g., interactive shell spawned inside a workload pod or sensitive file read).

### Track P4 — Dynamic Secrets & PKI (`modules/secrets-pki/`)
- **OpenBao** (dev/raft single-node lab mode with PVC) + **External Secrets Operator (ESO)** exposed behind `istio-ingress` (`https://bao.lab.localhost:8443`).
- Demonstrate migrating an app credential from a static Kubernetes Secret to a rotated `ExternalSecret` backed by OpenBao.
- **cert-manager** replacing static Terraform-generated ingress certificates with automated `Certificate` renewal (using a local CA `ClusterIssuer` or OpenBao PKI issuer).

### Track P5 — Distributed RWX Storage for KubeVirt (`modules/longhorn/` on `local-kvm`)
- Deploy **Longhorn** across `lab-kvm-node-1` and `lab-kvm-node-2` (requires `open-iscsi` + `nfs-common` added to cloud-init in `modules/libvirt-k3s-cluster`).
- Expose Longhorn UI (`https://longhorn.lab.localhost:8443` via `kvm-bridge`).
- Unlocks **zero-downtime live migration for persistent DataVolume VMs** (full Ubuntu/Fedora/Windows Server 2025 VMs) plus volume snapshots and CSI clones.

### Track P6 — Disaster Recovery (`modules/velero-minio/`)
- Deploy lightweight **MinIO** (local S3 endpoint + UI) and **Velero** with Kopia file-system backup.
- Add a repeatable DR drill (`make dr-drill`): back up `demo-app`, delete the namespace, restore via `velero restore create`, and verify HTTP 200 + SPIRE mTLS recovery.

### Track P7 — Chaos Engineering, Autoscaling & FinOps
- **Chaos Mesh**: Deploy controller + dashboard (`https://chaos.lab.localhost:8443`) to inject network delay, packet loss, and pod kills against `demo-app` while watching **Kiali**, **Tempo**, and **Grafana** react in real time.
- **KEDA**: Add a `ScaledObject` scaling `demo-app/productpage` from `1 → 4` replicas based on live Prometheus `istio_requests_total` RPS.
- **OpenCost**: Scrape Prometheus metrics to visualize per-namespace and per-workload cost breakdown in Grafana.

### Track P8 — GitOps Showcase Demo Apps (`gitops/`)
- **Hybrid Multi-Cluster App** (`k3d` Frontend ↔ `local-kvm` Alpine KubeVirt VM API) via Argo CD `ApplicationSet` (turns `local-kvm` green `Successful` in Argo CD).
- **Podinfo Canary** (`v1`/`v2` 80/20 Gateway API `HTTPRoute`, live `/headers` SPIFFE inspection, OTLP spans to Tempo).
- **Google Online Boutique** (11 gRPC services with per-SA SPIFFE `AuthorizationPolicy` micro-segmentation) or **OpenTelemetry Demo ("Astronomy Shop")** (`flagd` fault flags + Tempo ↔ Loki `trace_id` click-through).
- **Optional Windows Server 2025 Eval VM** on `local-kvm` (requires `disk_size_gb = 80`, UEFI Secure Boot + vTPM 2.0 + Hyper-V enlightenments + VirtIO drivers).

---

## 3. Suggested Implementation Order
1. **Quick Win (15 min)**: **Track P1** (GitHub Actions CI running `make test` on every PR).
2. **DevSecOps Core**: **Track P2** (Kyverno + Trivy Operator + Grafana CVE dashboard).
3. **Hybrid Multi-Cluster Showcase**: **Track P8 (Hybrid App + Podinfo)** + **Track P5 (Longhorn RWX)** on `local-kvm`.
4. **Runtime & Chaos Drills**: **Track P3** (Tetragon/Falco eBPF on `local-kvm`) + **Track P7** (Chaos Mesh + KEDA).
5. **Secrets & DR**: **Track P4** (OpenBao + ESO + cert-manager) + **Track P6** (Velero + MinIO).
