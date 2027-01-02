# K3s + SPIFFE/SPIRE + Istio STRICT mTLS + Grafana LGTM Lab (Terraform & Terragrunt Stack Monorepo)

A zero-cloud-cost, production-structured local Kubernetes zero-trust service-mesh, post-quantum TLS, cloud-native security, observability, and virtualization lab built on **k3s (via k3d)**, **SPIFFE / SPIRE `1.17.0`** (`ECDSA P-384` persistent PVC CA + opt-in FIPS 204 `ML-DSA-65`, native Envoy SDS via `csi.spiffe.io`), **Istio `1.32.2` `STRICT` mTLS + Post-Quantum Hybrid TLS 1.3 (`X25519MLKEM768`) + SPIFFE `AuthorizationPolicy`**, **Aqua Trivy Operator** (in-cluster CVE, ConfigAudit & RBAC posture scanning), and the full **Grafana LGTM + Kiali + Headlamp + Argo CD + Tornjak** stack—plus an optional **2-node libvirt/QEMU Nested KVM native K3s + KubeVirt `v1.10.0` + Cilium Tetragon (CO-RE eBPF runtime security)** stack bridged over HTTPS PQC into Argo CD, Grafana, and Istio Gateway—orchestrated end-to-end as **Terraform + Terragrunt Stacks** (`11` core units + `4` hybrid KVM units) with `37` native module unit tests, `mise` lockfile pinning, and `betterleaks` secret scanning.

---

## Architecture & Monorepo Stack

![Monorepo Architecture Diagram](docs/diagrams/architecture.png)

*(Pre-rendered from [docs/diagrams/architecture.mmd](docs/diagrams/architecture.mmd) via `make diagrams` so it renders cleanly in the GitHub Mobile app and web UI.)*

| Layer | Terragrunt Unit | Terraform Module | Key Components |
| :--- | :--- | :--- | :--- |
| **Cluster** | `00-cluster` | `modules/k3d-cluster` | 3-node K3s `v1.37.4` via `k3d` (Traefik disabled, Rootless Docker `KubeletInUserNamespace`, ports `8080`/`8443`) |
| **Gateway API** | `10-gateway-api` | `modules/gateway-api-crds` | Kubernetes Gateway API `v1.7.1` standard CRDs (`Gateway`, `HTTPRoute`) |
| **Identity Plane** | `15-spire` | `modules/spire` | Hardened SPIRE `1.17.0` Server (`ec-p384` CA/SVIDs, `1Gi` PVC persistence, opt-in `ml-dsa-65`), Agent DaemonSet (`k8s_psat`), Controller Manager, SPIFFE CSI Driver (`csi.spiffe.io`), `ClusterSPIFFEID` (`lab.local`), and **Tornjak** UI/API |
| **Service Mesh** | `20-istio-ambient` | `modules/istio-ambient` | Istio `1.32.2` Sidecar + native SPIRE SDS (`csi.spiffe.io`), **TLS 1.3 + `X25519MLKEM768`**, ECDSA P-384 Lab Ingress CA + HTTPS `:8443` Gateway, Envoy SSL curve stats, OTLP `Telemetry` |
| **Observability** | `30-observability` | `modules/observability` | Mesh-enrolled `kube-prometheus-stack` (`2d`/`2GB` cap), `Loki` (`48h` compactor retention), `Grafana Alloy`, `Tempo` (`24h`), SPIRE `PodMonitor`s, SPIRE, **PQC TLS (`pqc-tls-overview`)**, and **Security Posture (`security-posture-lab`)** Grafana dashboards |
| **Vulnerability Scanning** | `35-trivy-operator` | `modules/trivy-operator` | Aqua **Trivy Operator** (in-cluster `VulnerabilityReport`, `ConfigAuditReport`, `RbacAssessmentReport`, `ExposedSecretReport` CRDs + Prometheus `ServiceMonitor`) |
| **Mesh UI** | `40-kiali` | `modules/kiali` | Mesh-enrolled Kiali wired to Prometheus, Tempo, and Grafana + `HTTPRoute` |
| **Cluster UI** | `45-headlamp` | `modules/headlamp` | Mesh-enrolled Headlamp Kubernetes UI + `headlamp-admin` RBAC + `HTTPRoute` |
| **GitOps** | `46-argocd` | `modules/argocd` | Mesh-enrolled Argo CD (`server.insecure` behind Istio Gateway) + Prometheus `ServiceMonitor`s + `HTTPRoute` |
| **Demo Workload** | `50-demo-app` | `modules/demo-app` | Mesh-enrolled `demo-app` namespace (Bookinfo + background traffic generator) |
| **Zero-Trust Policy** | `60-mesh-security` | `modules/mesh-security` | Mesh-wide `PeerAuthentication: STRICT`, explicit SPIFFE-principal `AuthorizationPolicy` rules across all 4 app/platform namespaces, and `pqc-mtls-curves` `EnvoyFilter` (`TLSv1_3` + `X25519MLKEM768`) |

#### Optional Hybrid KubeVirt Stack (`live/local-kvm/`)

| Layer | Terragrunt Unit | Terraform Module | Key Components |
| :--- | :--- | :--- | :--- |
| **KVM Cluster** | `00-kvm-cluster` | `modules/libvirt-k3s-cluster` | 2 Ubuntu 24.04 libvirt/QEMU VMs (`4 vCPU / 8 GiB` each, `host-passthrough` Nested KVM, native K3s `v1.37.4+k3s1`, dedicated NAT network `192.168.124.0/24`) |
| **Virtualization** | `10-kubevirt` | `modules/kubevirt` | KubeVirt `v1.10.0` (hardware `/dev/kvm`, `LiveMigration`, `Snapshot`), CDI `v1.67.0`, KubeVirt Manager UI `v1.5.4`, live-migratable `vms/demo-cirros` VM |
| **Runtime Security (eBPF)** | `15-tetragon` | `modules/tetragon` | **Cilium Tetragon** CO-RE eBPF DaemonSet (`kube-system`, kernel BTF) + `TracingPolicy/detect-sensitive-file-access` (`/etc/shadow`, `/etc/gshadow`, `/etc/sudoers`) + Prometheus `:2112` |
| **Multi-Cluster Bridge** | `20-kvm-bridge` | `modules/kvm-bridge` | Registers `local-kvm` in `k3d` Argo CD, deploys Grafana Alloy to remote-write `kubevirt_*` & `tetragon_*` metrics over PQC HTTPS `:8443` into `k3d` Prometheus/Grafana, and proxies KubeVirt Manager at `http(s)://kubevirt.lab.localhost:8080/8443` |

### Repository Layout

```text
lab-mono-repo/
├── AGENTS.md                       # Workspace rules for AI agents (e.g., pre-rendered diagrams for GitHub Mobile)
├── Makefile                        # bootstrap, lock, hooks, secrets, diagrams, test, up/verify/down, kvm-*
├── mise.toml                       # Pinned CLI versions (k3d, kubectl, helm, terraform, terragrunt, istioctl, betterleaks, k9s, virtctl)
├── mise.lock                       # SHA-256 checksums, URLs, and provenance for linux-x64 & linux-arm64
├── renovate.json                   # Automated PRs for mise, Terraform providers, Helm charts, K3s, Istio & image digests
├── .betterleaks.toml               # Betterleaks secret & hardcoded-password detection rules
├── .githooks/
│   └── pre-commit                  # Blocks commits containing passwords, tokens, or API keys
├── docs/
│   ├── benchmarks/pqc-vs-classical-tls.md # Live PQC (X25519MLKEM768) vs classical TLS 1.3 benchmark results & analysis
│   ├── diagrams/                        # Mermaid sources (*.mmd) + pre-rendered PNGs (*.png) via `make diagrams`
│   ├── plans/post-quantum-encryption.md # Phased Post-Quantum TLS 1.3 (X25519MLKEM768) & SPIRE P-384/ML-DSA plan
│   └── screenshots/                     # Live screenshots of every component (k3d lab + hybrid KubeVirt stack)
├── scripts/
│   ├── install-tools.sh            # Fallback standalone CLI installer
│   ├── scan-secrets.sh             # Runs betterleaks config check, fs/git scans, and negative self-test
│   ├── run-unit-tests.sh           # Runs terraform test (15 modules), helm lint/template (11 charts), stack validate, betterleaks, E2E lint
│   ├── run-e2e.sh                  # Runs containerized Playwright browser E2E tests over CA-verified PQC HTTPS (:8443)
│   ├── bench-pqc.py                # Benchmarks PQC (X25519MLKEM768) vs classical (X25519, P-384) TLS 1.3 against the live lab
│   ├── verify-lab.sh               # Live end-to-end k3d cluster, SPIRE SVID, STRICT mTLS, PQC, Trivy Operator, HTTP, and LGTM checks
│   └── verify-kvm.sh               # Live end-to-end Nested KVM, live VM migration, Tetragon eBPF, KubeVirt UI, Argo CD, and Grafana checks
├── tests/
│   └── e2e/                        # Playwright E2E suite (6 spec files: ingress/auth, Grafana, Kiali/Tornjak, Trivy/Tetragon, KubeVirt, screenshots)
├── modules/                        # 15 reusable Terraform modules + native tests/*.tftest.hcl
│   ├── k3d-cluster/
│   ├── gateway-api-crds/
│   ├── spire/                      # + charts/spire-identities/
│   ├── istio-ambient/              # + charts/istio-ingress-gateway/
│   ├── mesh-security/              # + charts/mesh-security/ (STRICT mTLS + SPIFFE AuthorizationPolicies)
│   ├── observability/              # + charts/observability-extras/
│   ├── trivy-operator/             # Aqua Trivy Operator (CVE, ConfigAudit, RBAC, ExposedSecret scanning + ServiceMonitor)
│   ├── kiali/                      # + charts/kiali-route/
│   ├── headlamp/                   # + charts/headlamp-route/
│   ├── argocd/                     # + charts/argocd-route/
│   ├── demo-app/                   # + charts/demo-mesh-app/
│   ├── libvirt-k3s-cluster/        # 2-node libvirt/QEMU Nested KVM native K3s cluster (dmacvicar/libvirt v0.9)
│   ├── kubevirt/                   # + charts/kubevirt-workloads/ (KubeVirt v1.10.0, CDI, Manager UI, demo VM)
│   ├── tetragon/                   # + charts/tetragon-policies/ (Cilium Tetragon eBPF + TracingPolicies)
│   └── kvm-bridge/                 # + charts/kvm-bridge-k3d/ (Argo CD cluster, PQC Prometheus remote-write, UI HTTPRoute)
├── catalog/units/                  # 15 reusable Terragrunt catalog units (11 core + 4 hybrid KVM)
└── live/
    ├── root.hcl                    # Centralized local backend & repo root helper
    ├── local/
    │   └── terragrunt.stack.hcl    # Declarative Terragrunt Stack wiring the 11-unit rootless k3d lab
    └── local-kvm/
        └── terragrunt.stack.hcl    # Declarative Terragrunt Stack wiring the 4-unit hybrid libvirt KVM + KubeVirt + Tetragon stack
```

---

## System Running (Screenshots)

### Security Posture — Trivy CVEs & Tetragon eBPF Runtime (`https://grafana.lab.localhost:8443/d/security-posture-lab`)
Live Grafana dashboard unifying **Aqua Trivy Operator** image CVE & ConfigAudit findings on `k3d` (`40` Critical CVEs, `215` High CVEs, `294` ConfigAudit findings) with **Cilium Tetragon** CO-RE eBPF runtime events/s (`6,424` total events, `2` loaded `TracingPolicy` nodes, and `2` live `PROCESS_KPROBE` detections) remote-written over PQC HTTPS `:8443` from `local-kvm`:

![Grafana Security Posture Trivy and Tetragon eBPF Dashboard](docs/screenshots/18-grafana-security-posture-dashboard.png)

### Trivy Operator (`k3d`) & Cilium Tetragon eBPF (`local-kvm`) CLI Verification
Live proofs showing `14` Trivy `VulnerabilityReport` CRs (`1,035` `trivy_*` Prometheus series), `2/2` Ready `ds/tetragon` eBPF pods on `lab-kvm-node-1`/`lab-kvm-node-2`, active `TracingPolicy/detect-sensitive-file-access`, a live kernel `process_kprobe` JSON alert catching `/bin/head -n 1 /etc/shadow` inside `default/tetragon-probe`, and `4,754` `tetragon_*` series arriving in `k3d` Prometheus:

![Trivy Operator and Cilium Tetragon eBPF CLI Verification](docs/screenshots/19-trivy-tetragon-cli-proof.png)

### Post-Quantum TLS 1.3 (`X25519MLKEM768`) & Crypto Agility Overview (`https://grafana.lab.localhost:8443/d/pqc-tls-overview`)
Live Grafana dashboard confirming **`100.0%` PQC adoption** (`X25519MLKEM768` + `TLS 1.3`, `0` legacy `TLS 1.2` handshakes), real-time PQC handshake rates, `STRICT` `mutual_tls` mesh traffic, and active SPIRE SDS connections:

![Grafana Post-Quantum TLS X25519MLKEM768 Dashboard](docs/screenshots/16-grafana-pqc-tls-dashboard.png)

### Post-Quantum Cryptographic CLI Verification (`OpenSSL 3.5.3` + SPIRE `P-384` + Envoy Stats)
Live proofs showing `Negotiated TLS1.3 group: X25519MLKEM768` across HTTPS Ingress (`:8443`), `k3d` K3s API (`:6550`), and KVM K3s API (`:6443`), persistent SPIRE `1Gi` PVC with `ECDSA P-384` (`secp384r1`) SVIDs, and east-west Envoy sidecar `ssl_curves_X25519MLKEM768` counters:

![Post-Quantum TLS 1.3 and SPIRE P-384 CLI Verification](docs/screenshots/17-pqc-cli-proof.png)

### 0. SPIFFE / SPIRE Cryptographic X.509 SVIDs & Zero-Trust `STRICT` mTLS
All 3 K3s `v1.37.4` nodes attested via `k8s_psat`, live SPIRE-issued X.509 SVIDs (`issuer=C=US, O=Lab-SPIRE-CA, CN=lab.local`, `URI:spiffe://lab.local/ns/.../sa/...`) verified inside Envoy SDS across `demo-app`, `istio-ingress`, `observability`, `argocd`, and `headlamp`, enforced by `PeerAuthentication: STRICT` and SPIFFE `AuthorizationPolicy` rules:

![SPIFFE SPIRE X.509 SVID and STRICT mTLS Verification](docs/screenshots/10-spire-cli-proof.png)

### 1. Grafana — SPIFFE / SPIRE Identity & `STRICT` mTLS Overview (`http://grafana.lab.localhost:8080`)
Live Prometheus telemetry tracking `STRICT` `mutual_tls` request rates, active Envoy SDS connections & cached SPIFFE SVIDs per `spire-agent` node, synced workload entries, and HTTP status codes:

![Grafana SPIFFE SPIRE Identity and STRICT mTLS Dashboard](docs/screenshots/09-spire-mtls-dashboard.png)

### 2. Tornjak — SPIRE Identity Management UI (`http://tornjak.lab.localhost:8080`)
Official CNCF SPIRE management dashboard (`SPIRE: Active`) displaying attested `k8s_psat` agents, registered SPIFFE IDs (`spiffe://lab.local/ns/.../sa/...`), selectors, and trust bundles backed by `http://tornjak-api.lab.localhost:8080`:

![Tornjak SPIRE Identity Management UI](docs/screenshots/11-tornjak-spire-ui.png)

### 3. k3s Cluster, Istio, Gateway API & Observability Pods
All 3 k3s nodes (`Ready`), `istio-cni-node` + `ztunnel` DaemonSets, sidecarless Bookinfo pods enrolled with `PROTOCOL: HBONE`, L7 `waypoint` Gateway (`Programmed: True`), and full LGTM pods running with zero restarts:

![k3s Cluster, Istio Ambient HBONE Workloads, and Observability Pods](docs/screenshots/06-cluster-mesh-cli.png)

### 2. Grafana — Istio Ambient Mesh & Ztunnel Overview Dashboard (`http://grafana.lab.localhost:8080`)
Pre-provisioned Prometheus dashboard tracking L7 HTTP request rates (Gateway & Waypoint), L4 `ztunnel` `mutual_tls` connections/sec, P95 request latency, and `istiod` xDS pushes:

![Grafana Istio Ambient Mesh and Ztunnel Overview Dashboard](docs/screenshots/01-grafana-ambient-dashboard.png)

### 3. Grafana Explore — Loki Log Aggregation (`Grafana Alloy -> Loki`)
Live JSON Istio access logs and Kubernetes pod logs streamed by Grafana Alloy into Loki:

![Grafana Explore Loki Logs](docs/screenshots/02-grafana-loki-logs.png)

### 4. Grafana Explore — Tempo Distributed Tracing (`Istio OTLP -> Tempo`)
End-to-end OpenTelemetry traces emitted by the Istio Ingress Gateway and Ambient Waypoint into Tempo:

![Grafana Explore Tempo Distributed Traces](docs/screenshots/03-grafana-tempo-traces.png)

### 5. Kiali — Service Mesh Traffic Graph (`http://kiali.lab.localhost:8080`)
Live `demo-app` traffic topology showing HTTP & TCP flows across `productpage`, `details`, `reviews` (`v1`/`v2`), `ratings`, and `traffic-generator`:

![Kiali Service Mesh Traffic Graph](docs/screenshots/04-kiali-mesh-graph.png)

### 6. Headlamp — Kubernetes Cluster UI (`http://headlamp.lab.localhost:8080`)
Live CNCF Headlamp dashboard showing all 3 k3s nodes (`100% Ready`), 36/36 pods, resource utilization, Gateway API resources, and cluster events (generate a bearer token with `make headlamp-token`):

![Headlamp Kubernetes Cluster Overview](docs/screenshots/07-headlamp-ui.png)

### 7. Argo CD — GitOps Controller & UI (`http://argocd.lab.localhost:8080`)
Argo CD (`v3.6.7`) running in `server.insecure` mode behind the shared Istio Gateway API ingress with Prometheus `ServiceMonitor`s enabled (fetch the initial `admin` password with `make argocd-password`):

![Argo CD GitOps Dashboard](docs/screenshots/08-argocd-ui.png)

### 8. Demo Microservices App — Istio Bookinfo (`http://app.lab.localhost:8080/productpage`)
Bookinfo served through the shared Kubernetes Gateway API `istio-ingress` Gateway and routed via Ambient L4 `ztunnel` + L7 `waypoint`:

![Bookinfo Demo App](docs/screenshots/05-bookinfo-demo-app.png)

### 9. Hybrid KubeVirt Manager UI (`http://kubevirt.lab.localhost:8080`)
Dedicated 2-node libvirt/QEMU native K3s (`v1.37.4+k3s1`) cluster running **KubeVirt `v1.10.0`** + **CDI `v1.67.0`** with real hardware Nested KVM, proxied through the shared `k3d` Istio Gateway on port `8080`:

![KubeVirt Manager Hybrid KVM UI](docs/screenshots/12-kubevirt-manager-ui.png)

### 10. Grafana — KubeVirt Hybrid KVM Cluster Overview (`http://grafana.lab.localhost:8080`)
Live `kubevirt_*` telemetry (`6,153` series) scraped by Grafana Alloy on `local-kvm` and remote-written over Istio SPIRE mTLS into `k3d` Prometheus & Grafana, showing running VMIs, ready KVM `virt-handler` nodes, CDI status, VM memory footprint, and CPU usage:

![Grafana KubeVirt Hybrid KVM Dashboard](docs/screenshots/13-grafana-kubevirt-dashboard.png)

### 11. Argo CD — Multi-Cluster GitOps View (`http://argocd.lab.localhost:8080/settings/clusters`)
Declarative Phase 2 bridge registering the libvirt KVM K3s cluster (`local-kvm` at `https://192.168.124.11:6443`) alongside the local `k3d` `in-cluster` target in Argo CD:

![Argo CD Multi-Cluster KVM View](docs/screenshots/14-argocd-multicluster-kvm.png)

### 12. Hybrid KVM, Nested `/dev/kvm` & Zero-Downtime Live Migration CLI Proof
Both libvirt VMs (`lab-kvm-node-1` & `lab-kvm-node-2`) reporting hardware `devices.kubevirt.io/kvm=1k`, `kv/kubevirt` `Deployed`, `vms/demo-cirros` `Running` (`LIVE-MIGRATABLE: True`), and multiple `Succeeded` zero-downtime live migrations across nodes:

![Hybrid KubeVirt Nested KVM and Live Migration CLI Proof](docs/screenshots/15-kubevirt-kvm-cli-proof.png)

---

## Linux Setup Guide (All Common Distros)

### Hardware Recommendations
- **CPU**: 4+ cores (8+ recommended for fast startup)
- **RAM**: 8 GiB free minimum (16 GiB+ recommended for full LGTM + Kiali + Bookinfo)
- **Disk**: 15 GiB+ free for container images

### Step 1: Install Base System Packages & Docker

Choose your Linux distribution below to install any missing system prerequisites (`curl`, `git`, `make`, `tar`, `python3`, `uidmap`, `slirp4netns`, `fuse-overlayfs`, `dbus-user-session`) and Docker Engine.

<details open>
<summary><strong>Ubuntu / Debian (apt)</strong></summary>

```bash
# 1. Base utilities & rootless container prerequisites
sudo apt-get update
sudo apt-get install -y \
  ca-certificates curl git gnupg make tar unzip python3 \
  uidmap slirp4netns fuse-overlayfs dbus-user-session

# 2. Install Docker Engine from the official Docker repository
sudo install -m 0755 -d /etc/apt/keyrings
curl -fsSL https://download.docker.com/linux/$(. /etc/os-release && echo "$ID")/gpg \
  | sudo gpg --dearmor -o /etc/apt/keyrings/docker.gpg
sudo chmod a+r /etc/apt/keyrings/docker.gpg

echo \
  "deb [arch=$(dpkg --print-architecture) signed-by=/etc/apt/keyrings/docker.gpg] \
  https://download.docker.com/linux/$(. /etc/os-release && echo "$ID") \
  $(. /etc/os-release && echo "$VERSION_CODENAME") stable" \
  | sudo tee /etc/apt/sources.list.d/docker.list > /dev/null

sudo apt-get update
sudo apt-get install -y docker-ce docker-ce-cli containerd.io docker-ce-rootless-extras
```

</details>

<details>
<summary><strong>Fedora / RHEL / Rocky Linux / AlmaLinux (dnf)</strong></summary>

```bash
# 1. Base utilities & rootless container prerequisites
sudo dnf install -y \
  ca-certificates curl git make tar unzip python3 \
  shadow-utils slirp4netns fuse-overlayfs dbus-daemon

# 2. Add official Docker repo & install Docker Engine
# (Use "rhel" or "centos" instead of "fedora" on RHEL/Rocky/AlmaLinux)
sudo dnf install -y dnf-plugins-core
sudo dnf config-manager --add-repo https://download.docker.com/linux/fedora/docker-ce.repo 2>/dev/null \
  || sudo dnf config-manager addrepo --from-repofile=https://download.docker.com/linux/fedora/docker-ce.repo

sudo dnf install -y docker-ce docker-ce-cli containerd.io docker-ce-rootless-extras
```

</details>

<details>
<summary><strong>Arch Linux / Manjaro (pacman)</strong></summary>

```bash
# 1. Base utilities, rootless prerequisites & Docker Engine
sudo pacman -Syu --noconfirm \
  ca-certificates curl git make tar unzip python \
  shadow slirp4netns fuse-overlayfs docker docker-buildx

# 2. Optional: install rootless helper from AUR (or use Docker's upstream rootless script)
# curl -fsSL https://get.docker.com/rootless | sh
```

</details>

<details>
<summary><strong>openSUSE Leap / Tumbleweed (zypper)</strong></summary>

```bash
# 1. Base utilities, rootless prerequisites & Docker Engine
sudo zypper refresh
sudo zypper install -y \
  ca-certificates curl git make tar unzip python3 \
  shadow slirp4netns fuse-overlayfs docker docker-rootless-extras
```

</details>

---

### Step 2: Configure Docker (Rootless Recommended)

#### Option A: Rootless Docker (Recommended — No Root Daemon Required)

1. **Ensure subordinate UID/GID ranges exist** for your user:
   ```bash
   grep "^$(whoami):" /etc/subuid /etc/subgid || \
     sudo usermod --add-subuids 100000-165535 --add-subgids 100000-165535 "$(whoami)"
   ```

2. **Delegate cgroups v2 controllers (`cpu`, `cpuset`, `io`, `memory`, `pids`)** so k3s/kubelet can run cleanly inside rootless containers:
   ```bash
   sudo mkdir -p /etc/systemd/system/user@.service.d
   printf '[Service]\nDelegate=cpu cpuset io memory pids\n' \
     | sudo tee /etc/systemd/system/user@.service.d/delegate.conf
   sudo systemctl daemon-reload
   systemctl --user daemon-reexec
   ```

3. **Configure Rootless Docker log rotation** (rootless Docker ignores `/etc/docker/daemon.json` and reads `~/.config/docker/daemon.json`, so without this the outer `k3d-local-*` container logs grow unbounded):
   ```bash
   mkdir -p ~/.config/docker
   printf '{\n  "log-driver": "json-file",\n  "log-opts": {\n    "max-size": "10m",\n    "max-file": "3"\n  }\n}\n' \
     > ~/.config/docker/daemon.json
   ```

4. **Install and start Rootless Docker**:
   ```bash
   dockerd-rootless-setuptool.sh check
   dockerd-rootless-setuptool.sh install
   docker context use rootless
   systemctl --user enable --now docker.service
   sudo loginctl enable-linger "$(whoami)"
   ```

5. **Verify cgroups v2 delegation and rootless Docker**:
   ```bash
   cat /sys/fs/cgroup/user.slice/user-$(id -u).slice/user@$(id -u).service/app.slice/docker.service/cgroup.controllers
   # Expected: cpuset cpu io memory pids

   export DOCKER_HOST="unix:///run/user/$(id -u)/docker.sock"
   docker info --format 'Version={{.ServerVersion}} Cgroup={{.CgroupVersion}} Security={{.SecurityOptions}}'
   ```

#### Option B: Standard Rootful Docker (Alternative)

```bash
sudo systemctl enable --now docker
sudo usermod -aG docker "$(whoami)"
newgrp docker
docker info --format 'Version={{.ServerVersion}}'
```

---

### Step 3: Install Pinned CLI Tools via `mise` & Enable Secret Scanning (`betterleaks`)

All CLI tool versions (`k3d`, `kubectl`, `helm`, `terraform`, `terragrunt`, `istioctl`, and `betterleaks`) are pinned in [`mise.toml`](mise.toml) with SHA-256 checksums locked in [`mise.lock`](mise.lock) (`linux-x64` & `linux-arm64`) so every machine verifies identical binaries.

#### Recommended: One-Command Bootstrap (Installs `mise`, Checksum-Verified CLIs, and Git Hooks)

```bash
cd /home/andy/lab-mono-repo
make bootstrap
```

Or run `mise` directly without `make`:

```bash
curl -fsSL https://mise.run | sh
~/.local/bin/mise trust
~/.local/bin/mise install --locked
```

*(Whenever you update tool versions in `mise.toml`, run `make lock` to refresh SHA-256 hashes in `mise.lock`.)*

Activate `mise` and set `DOCKER_HOST` in your shell profile:

```bash
# bash (~/.bashrc)
echo 'export PATH="$HOME/.local/bin:$PATH"' >> ~/.bashrc
echo 'eval "$(~/.local/bin/mise activate bash)"' >> ~/.bashrc
echo 'export DOCKER_HOST="unix:///run/user/$(id -u)/docker.sock"' >> ~/.bashrc
source ~/.bashrc

# zsh (~/.zshrc):  eval "$(~/.local/bin/mise activate zsh)"
# fish (~/.config/fish/config.fish):  ~/.local/bin/mise activate fish | source

# Verify pinned versions managed by mise
mise ls
mise doctor
```

#### Secret & Password Leak Prevention (`betterleaks`)

`make bootstrap` (or `make hooks`) configures Git (`core.hooksPath=.githooks`) so **every `git commit` automatically scans staged files** with `betterleaks` using [`.betterleaks.toml`](.betterleaks.toml) (507 rules including a custom `hardcoded-password-assignment` rule):

```bash
# Run Betterleaks manually (config check + working tree + git history + negative leak self-test)
make secrets
```

No credentials are hardcoded in the repository—Grafana, Argo CD, and Headlamp fetch or generate secrets dynamically from Kubernetes (`make grafana-password`, `make argocd-password`, `make headlamp-token`).

<details>
<summary><strong>Fallback: Manual Per-Tool CLI Commands (Without mise)</strong></summary>

```bash
mkdir -p "$HOME/.local/bin"
export PATH="$HOME/.local/bin:$PATH"

# k3d
curl -s https://raw.githubusercontent.com/k3d-io/k3d/main/install.sh | K3D_INSTALL_DIR="$HOME/.local/bin" USE_SUDO=false bash

# kubectl
KUBECTL_VER="$(curl -fsSL https://dl.k8s.io/release/stable.txt)"
curl -fsSL "https://dl.k8s.io/release/${KUBECTL_VER}/bin/linux/amd64/kubectl" -o "$HOME/.local/bin/kubectl"
chmod +x "$HOME/.local/bin/kubectl"

# helm
curl -fsSL https://raw.githubusercontent.com/helm/helm/main/scripts/get-helm-3 | HELM_INSTALL_DIR="$HOME/.local/bin" USE_SUDO=false bash

# terraform (official HashiCorp release zip)
TF_VER="$(curl -fsSL https://checkpoint-api.hashicorp.com/v1/check/terraform | sed -n 's/.*"current_version":"\([^"]*\)".*/\1/p')"
curl -fsSL "https://releases.hashicorp.com/terraform/${TF_VER}/terraform_${TF_VER}_linux_amd64.zip" -o /tmp/tf.zip
unzip -o /tmp/tf.zip -d "$HOME/.local/bin" && rm -f /tmp/tf.zip

# terragrunt
TG_VER="$(curl -fsSL https://api.github.com/repos/gruntwork-io/terragrunt/releases/latest | sed -n 's/.*"tag_name": *"\([^"]*\)".*/\1/p' | head -n 1)"
curl -fsSL "https://github.com/gruntwork-io/terragrunt/releases/download/${TG_VER}/terragrunt_linux_amd64" -o "$HOME/.local/bin/terragrunt"
chmod +x "$HOME/.local/bin/terragrunt"

# istioctl
ISTIO_VER="$(curl -fsSL https://api.github.com/repos/istio/istio/releases/latest | sed -n 's/.*"tag_name": *"\([^"]*\)".*/\1/p' | head -n 1)"
curl -fsSL "https://github.com/istio/istio/releases/download/${ISTIO_VER}/istioctl-${ISTIO_VER}-linux-amd64.tar.gz" | tar -xz -C "$HOME/.local/bin"

# betterleaks
BL_VER="$(curl -fsSL https://api.github.com/repos/betterleaks/betterleaks/releases/latest | sed -n 's/.*"tag_name": *"v\?\([^"]*\)".*/\1/p' | head -n 1)"
curl -fsSL "https://github.com/betterleaks/betterleaks/releases/download/v${BL_VER}/betterleaks_${BL_VER}_linux_x64.tar.gz" | tar -xz -C "$HOME/.local/bin" betterleaks
```

</details>

---

## Quickstart & Day-to-Day Commands

```bash
# 1. Run all unit tests (terraform test, helm lint/template, terragrunt stack validate, betterleaks scan)
make test

# 2. Deploy the complete 11-unit Terragrunt stack
make up

# 3. Verify nodes, SPIRE SVIDs, STRICT mTLS, PQC TLS 1.3, Trivy Operator, HTTP routes, and live Prometheus/Loki/Tempo data
make verify

# 3b. Run Playwright browser E2E tests over CA-verified PQC HTTPS (:8443)
make e2e               # Core k3d browser E2E suite (11 tests -> .state/playwright-report/index.html)
make e2e-kvm           # Hybrid KVM browser E2E suite (4 tests: KubeVirt Manager, Argo CD multi-cluster, Tetragon)
make e2e-all           # Full 15-test browser E2E suite (core + hybrid KVM)
make screenshots       # Refresh README screenshots from live clusters via Playwright

# 4. Inspect cluster resources, local URLs, and retrieve lab credentials from Kubernetes Secrets
make status
make urls
make k9s               # Launch k9s directly against the local k3d cluster
eval "$(make kubeconfig)"  # Or export KUBECONFIG in your shell for kubectl / k9s
make grafana-password
make headlamp-token
make argocd-password

# 5. Fast local teardown (~3s: deletes k3d cluster + local state)
make down

#    Or run full reverse-DAG Terragrunt destroy across all 11 units:
make down-graceful
```

### Kubeconfig & `k9s` Terminal UI

Both clusters write isolated kubeconfigs under `.state/` (without mutating `~/.kube/config`):

```bash
# Launch k9s directly against either cluster
make k9s            # Local k3d cluster (.state/kubeconfig-local.yaml)
make kvm-k9s        # Hybrid KVM KubeVirt cluster (.state/kubeconfig-kvm.yaml)

# Or export KUBECONFIG into your current shell for kubectl / k9s / virtctl
eval "$(make kubeconfig)"       # k3d cluster
eval "$(make kvm-kubeconfig)"   # Hybrid KVM cluster

# Load BOTH clusters at once (switch inside k9s with ':ctx')
export KUBECONFIG="$PWD/.state/kubeconfig-local.yaml:$PWD/.state/kubeconfig-kvm.yaml"
k9s
```

### Local Access URLs

`*.localhost` resolves to `127.0.0.1` automatically on modern Linux/browsers (RFC 6761)—no `/etc/hosts` changes needed. All routes are available over **HTTP (`:8080`)** and **Post-Quantum HTTPS (`:8443`, TLS 1.3 + `X25519MLKEM768`, CA at `.state/lab-ingress-ca.crt`)**:

| Service | HTTP URL (`:8080`) | PQC HTTPS URL (`:8443`) | Credentials |
| :--- | :--- | :--- | :--- |
| **Grafana** (Metrics, Logs, Traces, Dashboards) | `http://grafana.lab.localhost:8080` | `https://grafana.lab.localhost:8443` | `admin` / `make grafana-password` |
| **Grafana — Security Posture** (Trivy CVEs & Tetragon eBPF) | `http://grafana.lab.localhost:8080/d/security-posture-lab` | `https://grafana.lab.localhost:8443/d/security-posture-lab` | `admin` / `make grafana-password` |
| **Grafana — Post-Quantum TLS** (`X25519MLKEM768`) | `http://grafana.lab.localhost:8080/d/pqc-tls-overview` | `https://grafana.lab.localhost:8443/d/pqc-tls-overview` | `admin` / `make grafana-password` |
| **Grafana — SPIFFE / SPIRE & STRICT mTLS** | `http://grafana.lab.localhost:8080/d/spire-mtls-lab` | `https://grafana.lab.localhost:8443/d/spire-mtls-lab` | `admin` / `make grafana-password` |
| **Grafana — KubeVirt Hybrid KVM** (opt-in) | `http://grafana.lab.localhost:8080/d/kubevirt-hybrid-kvm` | `https://grafana.lab.localhost:8443/d/kubevirt-hybrid-kvm` | `admin` / `make grafana-password` |
| **Kiali** (Service Mesh Graph) | `http://kiali.lab.localhost:8080` | `https://kiali.lab.localhost:8443` | Anonymous (lab mode) |
| **Headlamp** (Kubernetes Cluster UI) | `http://headlamp.lab.localhost:8080` | `https://headlamp.lab.localhost:8443` | Token via `make headlamp-token` |
| **Argo CD** (GitOps Controller & UI) | `http://argocd.lab.localhost:8080` | `https://argocd.lab.localhost:8443` | `admin` / `make argocd-password` |
| **Tornjak** (SPIRE Identity Management UI) | `http://tornjak.lab.localhost:8080` | `https://tornjak.lab.localhost:8443` | None (lab mode; API at `tornjak-api.lab.localhost`) |
| **KubeVirt Manager** (Hybrid KVM VM UI, opt-in) | `http://kubevirt.lab.localhost:8080` | `https://kubevirt.lab.localhost:8443` | None (enabled via `make kvm-up`; direct `http://192.168.124.11:30080`) |
| **Tetragon eBPF Metrics** (Hybrid KVM nodes, direct) | `http://192.168.124.11:2112/metrics` & `http://192.168.124.12:2112/metrics` | Scraped & remote-written via PQC HTTPS `:8443` | None (host-networked on `local-kvm`) |
| **Bookinfo Demo App** | `http://app.lab.localhost:8080/productpage` | `https://app.lab.localhost:8443/productpage` | None |

*(See [docs/plans/post-quantum-encryption.md](docs/plans/post-quantum-encryption.md) for the full Post-Quantum TLS 1.3 `X25519MLKEM768` and SPIRE P-384 / FIPS 204 `ML-DSA` architecture and verification commands.)*

### Remote Access via SSH / VS Code Remote - SSH

If the lab runs on a remote Linux host, forward ports `8080` (HTTP) and `8443` (PQC HTTPS):

- **VS Code Remote - SSH**: Open the **Ports** panel → **Forward a Port** → `8080` and `8443`, then open the `http://*.lab.localhost:8080` or `https://*.lab.localhost:8443` URLs directly in your local browser.
- **Persistent `~/.ssh/config`** (auto-forwards for both VS Code and terminal SSH):
  ```sshconfig
  Host lab-server
    HostName <remote-host-or-ip>
    User <your-user>
    LocalForward 8080 127.0.0.1:8080
    LocalForward 8443 127.0.0.1:8443
    LocalForward 6550 127.0.0.1:6550
  ```

### Post-Quantum Cryptography (PQC) — TLS 1.3 `X25519MLKEM768` & SPIRE `P-384`

The lab defends against **Harvest Now, Decrypt Later (HNDL)** attacks across control-plane, ingress, east-west service mesh, and cross-cluster traffic using NIST **FIPS 203 (`ML-KEM-768`)** hybrid key exchange (`X25519MLKEM768`) with **TLS 1.3** enforced everywhere (full architecture in [docs/plans/post-quantum-encryption.md](docs/plans/post-quantum-encryption.md)):

- **K3s API Servers (`:6550` & KVM `:6443`)**: Native Go `crypto/tls` negotiates `TLSv1.3` + `X25519MLKEM768`.
- **North-South HTTPS Ingress (`:8443`)**: `istio-ingress` terminates TLS 1.3 with an ECDSA P-384 wildcard `*.lab.localhost` certificate (public CA exported to `.state/lab-ingress-ca.crt`) and prefers `X25519MLKEM768`.
- **East-West Mesh mTLS**: Istio `meshConfig` (`TLSV1_3` + `tlsDefaults.ecdhCurves`) plus `EnvoyFilter/pqc-mtls-curves` enforce `TLSv1_3` + `X25519MLKEM768` on every Envoy sidecar mTLS connection (`TLSv1.2` = `0`).
- **SPIRE `1.17.0` Identity Plane**: Uses **`ec-p384`** CA and workload X.509-SVIDs persisted on a `1Gi` PVC (`spire-data-spire-server-0`), with validated opt-in support for FIPS 204 **`ml-dsa-65` / `ml-dsa-87`** (`ca_key_type` / `svid_key_type`).
- **Cross-Cluster Hybrid KVM Metrics**: `alloy-kvm` remote-writes `kubevirt_*` metrics to `https://prometheus-write.lab.localhost:8443/api/v1/write` over TLS 1.3 + `X25519MLKEM768` trusting the mounted Lab Ingress CA.
- **Grafana PQC Telemetry**: Open `https://grafana.lab.localhost:8443/d/pqc-tls-overview` (`Post-Quantum TLS (X25519MLKEM768) & Crypto Agility Overview`) to monitor PQC adoption share, handshake rates, and `TLSv1.2` regressions.

#### Verifying PQC From the CLI (Requires OpenSSL 3.5+ / curl 8.x)

```bash
# 1. Verify North-South HTTPS Ingress negotiates TLS 1.3 + X25519MLKEM768
echo | openssl s_client -connect 127.0.0.1:8443 -servername app.lab.localhost \
  -CAfile .state/lab-ingress-ca.crt -groups X25519MLKEM768 -brief

# 2. CA-verified HTTPS request against Bookinfo
curl --cacert .state/lab-ingress-ca.crt https://app.lab.localhost:8443/productpage -o /dev/null -w '%{http_code}\n'

# 3. Inspect live east-west Envoy sidecar X25519MLKEM768 counters
eval "$(make kubeconfig)"
POD=$(kubectl -n demo-app get pod -l app=productpage -o jsonpath='{.items[0].metadata.name}')
kubectl -n demo-app exec "$POD" -c istio-proxy -- \
  curl -fsS http://127.0.0.1:15000/stats/prometheus | grep -E 'ssl_curves_|ssl_versions_' | grep -v '^#'

# 4. Run full automated PQC + SPIRE + STRICT mTLS checks
make verify

# 5. Benchmark PQC (X25519MLKEM768) vs classical TLS 1.3 (X25519, P-384) against the live lab
make bench-pqc
#    Customize iterations or skip optional KVM API (:6443):
python3 scripts/bench-pqc.py --cold-n 50 --concurrent-n 200 --skip-kvm
```

*(Modes: `pqc_mode` in `live/local/terragrunt.stack.hcl` defaults to `"hybrid"` (`X25519MLKEM768`, `X25519`, `P-384`); switch to `"strict"` to restrict to `X25519MLKEM768` only and reject classical-only clients. See [docs/benchmarks/pqc-vs-classical-tls.md](docs/benchmarks/pqc-vs-classical-tls.md) for measured live benchmark results and technical analysis—cold handshake `+0.05 ms` vs `X25519`, `~0%` keep-alive overhead, and `~42%` faster than `P-384`.)*

### Cloud-Native Security Posture — Trivy Operator (`k3d`) & Cilium Tetragon eBPF (`local-kvm`)

The lab combines static/continuous Kubernetes vulnerability scanning with real Linux kernel CO-RE eBPF runtime security, unified in the **`Security Posture — Trivy CVEs & Tetragon eBPF Runtime`** Grafana dashboard (`https://grafana.lab.localhost:8443/d/security-posture-lab`):

- **Aqua Trivy Operator (`35-trivy-operator` on `live/local`)**: Continuously scans images, pod specs, RBAC roles, and exposed secrets across `demo-app`, `headlamp`, `argocd`, `observability`, `istio-system`, and `spire-server`, writing Kubernetes-native `VulnerabilityReport`, `ConfigAuditReport`, `RbacAssessmentReport`, and `ExposedSecretReport` CRs and exposing `trivy_*` metrics to Prometheus via `ServiceMonitor`.
- **Cilium Tetragon (`15-tetragon` on `live/local-kvm`)**: Runs as a privileged CO-RE eBPF DaemonSet directly on the 2 native Ubuntu 24.04 KVM K3s nodes (where full host kernel BTF and `CAP_BPF` are available without compromising rootless Docker on `k3d`). Ships with `TracingPolicy/detect-sensitive-file-access` watching container reads of `/etc/shadow`, `/etc/gshadow`, and `/etc/sudoers` (default `audit` mode; set `enforcement_mode = "enforce"` to add `Sigkill`). `alloy-kvm` scrapes Tetragon `:2112` and remote-writes `tetragon_*` metrics over **PQC HTTPS `:8443`** into `k3d` Prometheus/Grafana.

```bash
# Inspect live Trivy CVE & ConfigAudit reports on k3d
eval "$(make kubeconfig)"
kubectl get vulnerabilityreports,configauditreports -A

# Inspect Tetragon eBPF agent & TracingPolicy on local-kvm
eval "$(make kvm-kubeconfig)"
kubectl -n kube-system get ds tetragon && kubectl get tracingpolicy

# Trigger a safe runtime eBPF detection event (container reading /etc/shadow)
kubectl run tetragon-probe --rm -i --restart=Never --image=busybox:1.36 -- head -n 1 /etc/shadow
kubectl -n kube-system logs -l app.kubernetes.io/name=tetragon -c export-stdout --tail=50 | grep -i shadow
```

### Playwright Browser End-to-End Tests (`tests/e2e/`)

The repository ships a containerized **Playwright + pytest** browser E2E suite (`tests/e2e/`) built on `mcr.microsoft.com/playwright/python` so it runs cleanly on any Linux host without installing Node or host browsers:

- **CA-Verified PQC HTTPS (`:8443`)**: Imports `.state/lab-ingress-ca.crt` into Chromium's NSS trust store and `NODE_EXTRA_CA_CERTS` at runtime (`ignore_https_errors=False`), verifying every UI and API over real TLS 1.3 + `X25519MLKEM768` certificates.
- **Zero Hardcoded Secrets**: `scripts/run-e2e.sh` fetches Grafana/Argo CD passwords and a short-lived `1h` Headlamp token directly from Kubernetes at runtime.
- **6 Modular Test Suites**:
  - `test_01_ingress_and_apps.py` — Bookinfo HTTPS/HTTP smoke, Tornjak UI, Headlamp token login (3 Ready nodes), and Argo CD auth.
  - `test_02_grafana_dashboards.py` — Zero-error assertions on `pqc-tls-overview` (`100%` PQC, `0` TLS 1.2), `spire-mtls-lab`, `security-posture-lab`, and Loki/Tempo Explore datasources.
  - `test_03_zero_trust_mesh.py` — Tornjak SPIRE `k8s_psat` agents & workload entries + Kiali v2 `demo-app` workloads (`istioSidecar=true`, `isSpireManaged=true`) & mesh graph.
  - `test_04_security_posture.py` — Trivy Operator CVE/ConfigAudit metrics & Headlamp CRDs + (`@kvm`) Tetragon `TracingPolicy` & eBPF runtime metrics.
  - `test_05_kubevirt.py` (`@kvm`) — KubeVirt Manager `demo-cirros` VM status, Argo CD `local-kvm` cluster registration, and `kubevirt-hybrid-kvm` Grafana dashboard.
  - `test_06_screenshots.py` (`@screenshots`) — Repeatable `make screenshots` capture of live dashboards and UIs.
- **Reports & Failure Artifacts**: Every run generates a self-contained HTML report at `.state/playwright-report/index.html` and saves failure screenshots under `.state/playwright-report/failures/`.

### Optional Hybrid KubeVirt Stack (`live/local-kvm/` — Native K3s in 2 Libvirt VMs)

Keep your rootless Docker `k3d` lab (`live/local/`) untouched while running a dedicated **2-node libvirt/QEMU native K3s + KubeVirt `v1.10.0` + CDI `v1.67.0` + KubeVirt Manager** cluster with **real Nested KVM (`/dev/kvm`)**, **zero-downtime live VM migration**, and **Phase 2 integration** (auto-registered in `k3d` Argo CD, `kubevirt_*` metrics remote-written into `k3d` Prometheus/Grafana, and UI proxied at `http://kubevirt.lab.localhost:8080`).

1. **One-time host libvirt setup** (openSUSE modular sockets; on Ubuntu/Debian use `sudo systemctl enable --now libvirtd`):
   ```bash
   sudo usermod -aG libvirt "$USER"
   sudo systemctl enable --now virtqemud.socket virtnetworkd.socket virtstoraged.socket virtnodedevd.socket virtnwfilterd.socket virtsecretd.socket
   newgrp libvirt
   # If system Docker set iptables-legacy FORWARD to DROP, allow BOTH directions of libvirt virbr+ forwarding
   # (-i virbr+ for outbound, -o virbr+ for return traffic; verify both appear with:
   #  sudo iptables-legacy -nvL FORWARD | grep virbr)
   # Non-persistent across reboots — if you only use rootless Docker, you can instead run:
   #  sudo systemctl disable --now docker.service docker.socket
   sudo iptables-legacy -I FORWARD -i virbr+ -j ACCEPT
   sudo iptables-legacy -I FORWARD -o virbr+ -j ACCEPT
   ```
2. **Plan, deploy, verify, and tear down independently**:
   ```bash
   make kvm-plan       # Run Terragrunt stack plan across all 3 hybrid KVM units
   make kvm-up         # Provision 2 KVM VMs, native K3s, KubeVirt v1.10.0, CDI, UI & Phase 2 bridge
   make kvm-verify     # Verify /dev/kvm, live VM migration, UI, Argo CD cluster & Grafana metrics
   make kvm-status     # Inspect KVM nodes, KubeVirt CR, and VirtualMachines
   make kvm-k9s        # Launch k9s against the hybrid KVM KubeVirt cluster
   make kvm-kubeconfig # Print 'export KUBECONFIG=...' for the hybrid KVM cluster
   make kvm-down       # Cleanly destroy VMs, libvirt network/pool, and Phase 2 bridge
   ```

#### Testing KubeVirt VM Failover via CLI

Export the KVM cluster kubeconfig first:
```bash
export KUBECONFIG=/home/andy/lab-mono-repo/.state/kubeconfig-kvm.yaml
```

- **Option 1 — Planned Node Maintenance (Zero-Downtime Live Migration via `kubectl drain`)**:
  `vms/demo-cirros` sets `evictionStrategy: LiveMigrate`, so draining its host node automatically live-migrates the VM to the surviving node without losing uptime:
  ```bash
  # Check which node demo-cirros is currently running on
  kubectl -n vms get vmi demo-cirros -o wide

  # Drain that node (replace <node> with lab-kvm-node-1 or lab-kvm-node-2)
  kubectl drain <node> --ignore-daemonsets --delete-emptydir-data

  # Confirm live migration succeeded and the VM moved nodes
  kubectl -n vms get vmi,vmim -o wide

  # Re-enable scheduling on the drained node
  kubectl uncordon <node>
  ```
  *(To trigger a direct live migration without draining: `virtctl migrate demo-cirros -n vms`. You can also keep `virtctl console demo-cirros -n vms` open in a second terminal to watch the VM stay up continuously across the migration.)*

- **Option 2 — Unplanned Hard Node Crash (Power Off Worker Node `lab-kvm-node-2`)**:
  Simulate sudden power loss on the worker VM (`lab-kvm-node-2`; keep `lab-kvm-node-1` up as it is the single K3s control-plane node):
  ```bash
  # 1. Confirm demo-cirros is on lab-kvm-node-2 (if on node-1, run: virtctl migrate demo-cirros -n vms)
  kubectl -n vms get vmi demo-cirros -o wide

  # 2. Simulate hard power loss on lab-kvm-node-2
  virsh -c qemu:///system destroy lab-kvm-node-2

  # 3. Watch node-2 become NotReady (~40s) and KubeVirt reschedule demo-cirros onto lab-kvm-node-1
  watch -n 3 'kubectl get nodes; echo ""; kubectl -n vms get vm,vmi,pods -o wide'
  ```
  - **Timing & fast-forward option**: Kubernetes marks the powered-off node `NotReady` after ~`40s` and waits ~`5m` (default `not-ready` taint toleration) before evicting pods and booting the VM on `lab-kvm-node-1`. To trigger immediate failover during a lab drill once `lab-kvm-node-2` shows `NotReady`, force-delete the stuck launcher pod:
    ```bash
    kubectl -n vms delete pod -l kubevirt.io/domain=demo-cirros --grace-period=0 --force
    ```
  - **Bring `lab-kvm-node-2` back online** when finished:
    ```bash
    virsh -c qemu:///system start lab-kvm-node-2
    kubectl get nodes -w
    ```

---

## Troubleshooting

- **`failed to find cpu cgroup (v2)` on Rootless Docker**: Ensure `/etc/systemd/system/user@.service.d/delegate.conf` sets `Delegate=cpu cpuset io memory pids`, then run `sudo systemctl daemon-reload && systemctl --user daemon-reexec && systemctl --user restart docker.service`.
- **`open /dev/kmsg: operation not permitted`**: Already handled automatically by `enable_rootless_mode = true` in `modules/k3d-cluster` (sets `--kubelet-arg=feature-gates=KubeletInUserNamespace=true` on all k3d nodes).
- **Pods on one k3d node stuck in `Init:1/2` or `CrashLoopBackOff` with `lookup ...: i/o timeout` on Rootless Docker**: Under rootless Docker on newer kernels (e.g. Linux 7.x), `br_netfilter` does not hook L2 bridged packets on `cni0` inside the non-init container network namespace, so same-node Pod-to-ClusterIP return traffic (such as CoreDNS, `kubernetes.default.svc`, or `istiod`) bypasses `conntrack` and times out. Already handled automatically by `enable_rootless_mode = true` in `modules/k3d-cluster` (sets `--kube-proxy-arg=masquerade-all=true` on all k3d nodes).
- **`make test` fails with `An argument named "override_during" is not expected here`**: Terragrunt v1.x defaults to `tofu` when OpenTofu is on `PATH`, and OpenTofu does not support Terraform's `override_during = plan` test syntax. Handled automatically by `terraform_binary = "terraform"` in `live/root.hcl`.
- **`make kvm-up` stalls in `wait_for_k3s` (K3s never installs inside `lab-kvm-node-1`)**: System `docker.service` sets `iptables-legacy` `FORWARD` policy to `DROP` while `virtnetworkd` manages NAT in `nftables`, causing outbound `curl https://get.k3s.io` from the VMs to time out. Ensure **both** `-i virbr+` (outbound) and `-o virbr+` (return traffic) rules exist (`sudo iptables-legacy -nvL FORWARD | grep virbr`), re-applying `sudo iptables-legacy -I FORWARD -i virbr+ -j ACCEPT && sudo iptables-legacy -I FORWARD -o virbr+ -j ACCEPT` after reboot (or disable rootful Docker with `sudo systemctl disable --now docker.service docker.socket` if you only use rootless Docker), then run `make kvm-down && make kvm-up`. `scripts/check-kvm-host.sh` automatically checks this in `make test`, `make kvm-up`, and `make kvm-verify`.
- **`make kvm-up` fails on `kubevirt-workloads` with `no endpoints available for service "virt-api"`**: Introducing CDI `DataSource` CRDs after KubeVirt triggers a simultaneous graceful restart of `virt-api` (`reinit due to CDI api change`). Handled automatically in `modules/kubevirt/main.tf`, which installs CDI before KubeVirt, waits for `deploy/virt-api` rollout + ready endpoints, and sets `atomic = true` + `cleanup_on_fail = true` on `helm_release.kubevirt_workloads`.
- **`make kvm-up` fails with `pool 'lab-kvm' already exists` or `network 'lab-kvm' already exists`**: `make down` and `make clean` are scoped to `live/local` so they preserve `.tfstate/local-kvm`. If libvirt objects were orphaned without matching Terraform state, remove the `lab-kvm-node-*` domains, `lab-kvm` pool/volumes, and `lab-kvm` network with `virsh -c qemu:///system`, then re-run `make kvm-up`.
- **`*.lab.localhost` fails to resolve on older `systemd-resolved` / minimal shells**: Test with `curl --resolve grafana.lab.localhost:8080:127.0.0.1 http://grafana.lab.localhost:8080/api/health` or add `127.0.0.1 grafana.lab.localhost kiali.lab.localhost app.lab.localhost` to `/etc/hosts`.
- **Istio Helm chart pull issues**: `modules/istio-ambient` uses Istio's official OCI registry (`oci://ghcr.io/istio/release/charts`) to avoid legacy GCS bucket `index.yaml` issues.
