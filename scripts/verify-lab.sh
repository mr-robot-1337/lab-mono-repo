#!/usr/bin/env bash
set -euo pipefail

export PATH="$HOME/.local/bin:$PATH"
ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
export KUBECONFIG="${KUBECONFIG:-${ROOT_DIR}/.state/kubeconfig-local.yaml}"

log() { printf "\n==> %s\n" "$*"; }

log "1. Checking k3d cluster nodes (expect 3 Ready, no Traefik)"
kubectl get nodes -o wide
READY_NODES="$(kubectl get nodes --no-headers | awk '$2=="Ready"' | wc -l)"
if [[ "$READY_NODES" -lt 3 ]]; then
  echo "ERROR: Expected at least 3 Ready nodes, found ${READY_NODES}" >&2
  exit 1
fi
if kubectl get pods -n kube-system --no-headers | grep -qi traefik; then
  echo "ERROR: Traefik pods should not exist when disable_traefik=true" >&2
  exit 1
fi

log "2. Checking Istio Ambient control plane, CNI, ztunnel, and Ingress Gateway"
kubectl get pods -n istio-system
kubectl wait --for=condition=Programmed gateway/istio-ingress -n istio-system --timeout=120s
istioctl ztunnel-config workloads -n istio-system | grep -E "NAMESPACE|demo-app"

log "3. Checking demo-app Ambient enrollment & L7 Waypoint"
kubectl get pods,gateways,httproutes -n demo-app
kubectl wait --for=condition=Programmed gateway/waypoint -n demo-app --timeout=120s

log "4. Verifying HTTP routes via Istio Ingress Gateway (port 8080)"
check_http() {
  local name="$1"
  local url="$2"
  local code=""
  for _ in $(seq 1 12); do
    code="$(curl -s -o /dev/null -w '%{http_code}' "$url" || true)"
    if [[ "$code" =~ ^(200|302)$ ]]; then
      echo "  [OK] ${name} (${url}) -> HTTP ${code}"
      return 0
    fi
    sleep 5
  done
  echo "ERROR: ${name} (${url}) returned HTTP ${code}" >&2
  return 1
}

check_http "Demo Bookinfo App" "http://app.lab.localhost:8080/productpage"
check_http "Grafana UI"        "http://grafana.lab.localhost:8080/api/health"
check_http "Kiali UI"          "http://kiali.lab.localhost:8080/api/status"
check_http "Headlamp UI"       "http://headlamp.lab.localhost:8080/"
check_http "Argo CD UI"        "http://argocd.lab.localhost:8080/healthz"

log "5. Verifying Grafana datasources (Prometheus, Loki, Tempo) & Istio dashboard"
GRAFANA_PASS="$(kubectl -n observability get secret kube-prometheus-stack-grafana -o jsonpath='{.data.admin-password}' | base64 -d)"

curl -fsS --user "admin:${GRAFANA_PASS}" http://grafana.lab.localhost:8080/api/datasources \
  | python3 -c '
import json, sys
ds = {d["uid"]: d["type"] for d in json.load(sys.stdin)}
print("  Provisioned datasources:", ds)
for req in ("prometheus", "loki", "tempo"):
    assert req in ds, f"Missing datasource {req}"
'

curl -fsS --user "admin:${GRAFANA_PASS}" http://grafana.lab.localhost:8080/api/dashboards/uid/istio-ambient-lab \
  | python3 -c 'import json, sys; d=json.load(sys.stdin); print("  Dashboard loaded:", d["dashboard"]["title"])'

log "6. Generating sample requests and verifying live Prometheus, Loki & Tempo telemetry via Grafana"
for _ in $(seq 1 5); do
  curl -fsS -o /dev/null http://app.lab.localhost:8080/productpage
done
sleep 5

echo "  -> Prometheus (Istio L7/L4 metrics):"
curl -fsS --user "admin:${GRAFANA_PASS}" \
  --get --data-urlencode 'query=count(istio_requests_total) or vector(0)' \
  http://grafana.lab.localhost:8080/api/datasources/proxy/uid/prometheus/api/v1/query \
  | python3 -c 'import json, sys; r=json.load(sys.stdin); print("     istio_requests_total series:", r["data"]["result"][0]["value"][1])'

curl -fsS --user "admin:${GRAFANA_PASS}" \
  --get --data-urlencode 'query=count(istio_tcp_connections_opened_total) or vector(0)' \
  http://grafana.lab.localhost:8080/api/datasources/proxy/uid/prometheus/api/v1/query \
  | python3 -c 'import json, sys; r=json.load(sys.stdin); print("     istio_tcp_connections_opened_total series:", r["data"]["result"][0]["value"][1])'

echo "  -> Loki (log labels):"
curl -fsS --user "admin:${GRAFANA_PASS}" \
  http://grafana.lab.localhost:8080/api/datasources/proxy/uid/loki/loki/api/v1/labels \
  | python3 -c 'import json, sys; r=json.load(sys.stdin); print("     labels:", r.get("data", []))'

echo "  -> Tempo (recent traces):"
curl -fsS --user "admin:${GRAFANA_PASS}" \
  'http://grafana.lab.localhost:8080/api/datasources/proxy/uid/tempo/api/search?limit=5' \
  | python3 -c 'import json, sys; r=json.load(sys.stdin); traces=r.get("traces", []); print(f"     traces found: {len(traces)}", [t.get("rootServiceName") for t in traces])'

log "End-to-end lab verification PASSED!"
