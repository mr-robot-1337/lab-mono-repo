#!/usr/bin/env bash
set -euo pipefail

export PATH="$HOME/.local/share/mise/shims:$HOME/.local/bin:$PATH"
ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
KVM_KUBECONFIG="${KVM_KUBECONFIG:-${ROOT_DIR}/.state/kubeconfig-kvm.yaml}"
K3D_KUBECONFIG="${K3D_KUBECONFIG:-${ROOT_DIR}/.state/kubeconfig-local.yaml}"
HTTP_PORT="${HTTP_PORT:-8080}"

log() { printf "\n==> %s\n" "$*"; }

log "0. Checking host KVM/libvirt forwarding prerequisites"
bash "${ROOT_DIR}/scripts/check-kvm-host.sh" --mode verify

if [[ ! -f "$KVM_KUBECONFIG" ]]; then
  echo "ERROR: KVM kubeconfig not found at $KVM_KUBECONFIG. Run 'make kvm-up' first." >&2
  exit 1
fi

log "1. Checking KVM K3s VM nodes (expect 2 Ready with hardware /dev/kvm)"
kubectl --kubeconfig "$KVM_KUBECONFIG" get nodes -o wide
ready_nodes=$(kubectl --kubeconfig "$KVM_KUBECONFIG" get nodes --no-headers | awk '$2=="Ready"' | wc -l)
if [[ "$ready_nodes" -lt 2 ]]; then
  echo "ERROR: Expected at least 2 Ready KVM nodes, found ${ready_nodes}" >&2
  exit 1
fi

kvm_nodes=$(kubectl --kubeconfig "$KVM_KUBECONFIG" get nodes -o jsonpath='{range .items[*]}{.metadata.name}={.status.allocatable.devices\.kubevirt\.io/kvm}{"\n"}{end}')
echo "$kvm_nodes"
if echo "$kvm_nodes" | grep -qE '=$|=0$'; then
  echo "ERROR: Not all KVM nodes report allocatable devices.kubevirt.io/kvm!" >&2
  exit 1
fi

log "2. Checking KubeVirt, CDI, and KubeVirt Manager status"
kubectl --kubeconfig "$KVM_KUBECONFIG" -n kubevirt get kv kubevirt -o custom-columns=NAME:.metadata.name,PHASE:.status.phase,VERSION:.status.observedKubeVirtVersion
kubectl --kubeconfig "$KVM_KUBECONFIG" -n kubevirt wait --for=condition=Available kv/kubevirt --timeout=120s
kubectl --kubeconfig "$KVM_KUBECONFIG" -n cdi wait --for=condition=Available cdi/cdi --timeout=120s
kubectl --kubeconfig "$KVM_KUBECONFIG" -n kubevirt-manager rollout status deploy/kubevirt-manager --timeout=120s

log "3. Verifying Demo VirtualMachineInstance is Running under hardware KVM"
for i in $(seq 1 60); do
  phase=$(kubectl --kubeconfig "$KVM_KUBECONFIG" -n vms get vmi demo-cirros -o jsonpath='{.status.phase}' 2>/dev/null || true)
  if [[ "$phase" == "Running" ]]; then
    break
  fi
  sleep 3
done
kubectl --kubeconfig "$KVM_KUBECONFIG" -n vms get vm,vmi -o wide
source_node=$(kubectl --kubeconfig "$KVM_KUBECONFIG" -n vms get vmi demo-cirros -o jsonpath='{.status.nodeName}')
if [[ -z "$source_node" ]]; then
  echo "ERROR: demo-cirros VMI is not running on a node" >&2
  exit 1
fi
echo "  [OK] demo-cirros Running on ${source_node}"

log "4. Testing zero-downtime Live Migration across the 2 KVM nodes"
KUBECONFIG="$KVM_KUBECONFIG" virtctl migrate demo-cirros -n vms
for i in $(seq 1 60); do
  mig_phase=$(kubectl --kubeconfig "$KVM_KUBECONFIG" -n vms get vmim --sort-by=.metadata.creationTimestamp -o jsonpath='{.items[-1].status.phase}' 2>/dev/null || true)
  if [[ "$mig_phase" == "Succeeded" ]]; then
    break
  elif [[ "$mig_phase" == "Failed" ]]; then
    kubectl --kubeconfig "$KVM_KUBECONFIG" -n vms describe vmim >&2
    exit 1
  fi
  sleep 3
done
target_node=$(kubectl --kubeconfig "$KVM_KUBECONFIG" -n vms get vmi demo-cirros -o jsonpath='{.status.nodeName}')
echo "  [OK] Live migration Succeeded: ${source_node} -> ${target_node}"
if [[ "$source_node" == "$target_node" ]]; then
  echo "ERROR: Expected VMI to move to a different node during live migration" >&2
  exit 1
fi

log "5. Verifying Cilium Tetragon eBPF Runtime Security (DaemonSet, TracingPolicy & kernel BPF programs)"
kubectl --kubeconfig "$KVM_KUBECONFIG" -n kube-system rollout status ds/tetragon --timeout=120s
TETRAGON_READY="$(kubectl --kubeconfig "$KVM_KUBECONFIG" -n kube-system get ds tetragon -o jsonpath='{.status.numberReady}')"
echo "  [Tetragon] Ready eBPF agent pods: ${TETRAGON_READY}"
if [[ "${TETRAGON_READY:-0}" -lt 2 ]]; then
  echo "ERROR: Expected at least 2 Ready Tetragon DaemonSet pods on KVM nodes, found ${TETRAGON_READY}" >&2
  exit 1
fi
kubectl --kubeconfig "$KVM_KUBECONFIG" get tracingpolicy detect-sensitive-file-access -o custom-columns=NAME:.metadata.name,CREATED:.metadata.creationTimestamp

log "6. Verifying Phase 2 Bridge (KubeVirt UI via k3d Gateway, Argo CD cluster, KubeVirt & Tetragon metrics, PQC TLS 1.3)"
KVM_API_GROUP="$(echo | openssl s_client -connect 192.168.124.11:6443 -groups X25519MLKEM768 -brief 2>&1 | grep 'Negotiated TLS1.3 group' || true)"
echo "  [KVM K3s API :6443] ${KVM_API_GROUP}"
echo "$KVM_API_GROUP" | grep -q "X25519MLKEM768"

ui_code=$(curl -sS -o /dev/null -w '%{http_code}' -H "Host: kubevirt.lab.localhost" "http://127.0.0.1:${HTTP_PORT}/")
if [[ "$ui_code" != "200" ]]; then
  echo "ERROR: KubeVirt Manager UI via http://kubevirt.lab.localhost:${HTTP_PORT}/ returned HTTP ${ui_code}" >&2
  exit 1
fi
echo "  [OK] KubeVirt Manager UI (http://kubevirt.lab.localhost:${HTTP_PORT}/) -> HTTP 200"

if [[ -f "$K3D_KUBECONFIG" ]]; then
  kubectl --kubeconfig "$K3D_KUBECONFIG" -n argocd get secret cluster-local-kvm >/dev/null
  echo "  [OK] Argo CD cluster secret cluster-local-kvm registered on k3d"

  echo "  Waiting for KubeVirt and Tetragon metrics remote-write in k3d Prometheus..."
  GRAFANA_PASS=$(kubectl --kubeconfig "$K3D_KUBECONFIG" -n observability get secret kube-prometheus-stack-grafana -o jsonpath='{.data.admin-password}' | base64 -d)
  dash_title=$(curl -fsS --user "admin:${GRAFANA_PASS}" -H "Host: grafana.lab.localhost" \
    "http://127.0.0.1:${HTTP_PORT}/api/dashboards/uid/kubevirt-hybrid-kvm" \
    | python3 -c 'import json, sys; print(json.load(sys.stdin).get("dashboard", {}).get("title", ""))')
  echo "  [OK] Grafana dashboard loaded: ${dash_title}"

  kv_series=0
  for i in $(seq 1 24); do
    kv_series=$(curl -fsS --user "admin:${GRAFANA_PASS}" -H "Host: grafana.lab.localhost" \
      --data-urlencode 'query=count({__name__=~"kubevirt_.*",cluster="local-kvm"})' \
      "http://127.0.0.1:${HTTP_PORT}/api/datasources/proxy/uid/prometheus/api/v1/query" \
      | python3 -c 'import json, sys; r=json.load(sys.stdin)["data"]["result"]; print(r[0]["value"][1] if r else 0)' 2>/dev/null || echo 0)
    if [[ "${kv_series:-0}" -gt 0 ]]; then
      break
    fi
    sleep 5
  done
  echo "  [OK] k3d Prometheus KubeVirt metric series (cluster=\"local-kvm\"): ${kv_series}"
  if [[ "${kv_series:-0}" -le 0 ]]; then
    echo "ERROR: No kubevirt_* metrics received in k3d Prometheus via remote-write" >&2
    exit 1
  fi

  tet_series=0
  for i in $(seq 1 24); do
    tet_series=$(curl -fsS --user "admin:${GRAFANA_PASS}" -H "Host: grafana.lab.localhost" \
      --data-urlencode 'query=count({__name__=~"tetragon_.*",cluster="local-kvm"})' \
      "http://127.0.0.1:${HTTP_PORT}/api/datasources/proxy/uid/prometheus/api/v1/query" \
      | python3 -c 'import json, sys; r=json.load(sys.stdin)["data"]["result"]; print(r[0]["value"][1] if r else 0)' 2>/dev/null || echo 0)
    if [[ "${tet_series:-0}" -gt 0 ]]; then
      break
    fi
    sleep 5
  done
  echo "  [OK] k3d Prometheus Tetragon eBPF metric series (cluster=\"local-kvm\"): ${tet_series}"
  if [[ "${tet_series:-0}" -le 0 ]]; then
    echo "ERROR: No tetragon_* metrics received in k3d Prometheus via remote-write" >&2
    exit 1
  fi
fi

log "End-to-end Hybrid KubeVirt + Nested KVM + Tetragon eBPF + Phase 2 Bridge verification PASSED!"
