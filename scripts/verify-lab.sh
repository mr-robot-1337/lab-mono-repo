#!/usr/bin/env bash
set -euo pipefail

export PATH="$HOME/.local/share/mise/shims:$HOME/.local/bin:$PATH"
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

log "2. Checking SPIRE Server, Agents, CSI Driver, and Attested Nodes"
kubectl get pods -n spire-server
kubectl get pods -n spire-system
ATTESTED_AGENTS="$(kubectl exec -n spire-server spire-server-0 -c spire-server -- /opt/spire/bin/spire-server agent list | grep -c 'SPIFFE ID' || true)"
echo "  Attested SPIRE agents: ${ATTESTED_AGENTS}"
if [[ "$ATTESTED_AGENTS" -lt 3 ]]; then
  echo "ERROR: Expected at least 3 attested SPIRE agents, found ${ATTESTED_AGENTS}" >&2
  exit 1
fi
kubectl get clusterspiffeid

log "3. Checking Istio control plane, Gateway, and STRICT PeerAuthentication"
kubectl get pods -n istio-system
kubectl wait --for=condition=Programmed gateway/istio-ingress -n istio-system --timeout=120s
kubectl get peerauthentication,authorizationpolicy -A

log "4. Cryptographically verifying SPIRE-issued X.509 SVIDs in Envoy SDS (productpage & istio-ingress)"
verify_spire_svid() {
  local ns="$1"
  local selector="$2"
  local expected_spiffe="$3"
  local pod
  pod="$(kubectl get pod -n "$ns" -l "$selector" -o jsonpath='{.items[0].metadata.name}')"
  local cert_info
  cert_info="$(istioctl proxy-config secret "${pod}.${ns}" -o json | python3 -c '
import base64, json, subprocess, sys
data = json.load(sys.stdin)
for s in data.get("dynamicActiveSecrets", []):
    if s.get("name") == "default":
        pem = base64.b64decode(s["secret"]["tlsCertificate"]["certificateChain"]["inlineBytes"])
        out = subprocess.check_output(["openssl", "x509", "-noout", "-issuer", "-subject", "-ext", "subjectAltName"], input=pem).decode()
        print(out.strip())
        sys.exit(0)
sys.exit(1)
')"
  echo "  [${ns}/${pod}]"
  echo "$cert_info" | sed 's/^/    /'
  echo "$cert_info" | grep -q "Lab-SPIRE-CA" || { echo "ERROR: Cert issuer is not Lab-SPIRE-CA!" >&2; exit 1; }
  echo "$cert_info" | grep -q "URI:${expected_spiffe}" || { echo "ERROR: Missing expected SPIFFE SAN ${expected_spiffe}!" >&2; exit 1; }
}

verify_spire_svid "demo-app" "app=productpage" "spiffe://lab.local/ns/demo-app/sa/bookinfo-productpage"
verify_spire_svid "istio-system" "gateway.networking.k8s.io/gateway-name=istio-ingress" "spiffe://lab.local/ns/istio-system/sa/istio-ingress-istio"

log "5. Verifying HTTP routes via Istio Ingress Gateway (port 8080) over STRICT SPIRE mTLS"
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
check_http "Tornjak SPIRE UI"  "http://tornjak.lab.localhost:8080/"
check_http "Tornjak SPIRE API" "http://tornjak-api.lab.localhost:8080/api/v1/spire/serverinfo"

log "6. Negative Security Tests: STRICT mTLS blocks plaintext & SPIFFE AuthorizationPolicy blocks unauthorized identity"
kubectl delete pod mtls-plaintext-probe -n default --ignore-not-found=true >/dev/null 2>&1 || true
if kubectl run mtls-plaintext-probe -n default --rm -i --restart=Never --image=curlimages/curl:8.11.1 -- \
  curl -sf --max-time 5 http://productpage.demo-app.svc.cluster.local:9080/productpage >/dev/null 2>&1; then
  echo "ERROR: Plaintext request from unmeshed pod unexpectedly succeeded under STRICT mTLS!" >&2
  exit 1
else
  echo "  [OK] STRICT mTLS rejected plaintext request from unmeshed default/mtls-plaintext-probe."
fi

LOADGEN_POD="$(kubectl get pod -n demo-app -l app=traffic-generator -o jsonpath='{.items[0].metadata.name}')"
DENY_CODE="$(kubectl exec -n demo-app "$LOADGEN_POD" -c curl -- \
  curl -s -o /dev/null -w '%{http_code}' --max-time 5 http://headlamp.headlamp.svc.cluster.local/ || true)"
if [[ "$DENY_CODE" == "403" ]]; then
  echo "  [OK] SPIFFE AuthorizationPolicy denied unauthorized cross-namespace call (demo-app -> headlamp) with HTTP 403."
else
  echo "ERROR: Expected HTTP 403 for unauthorized demo-app -> headlamp call, got HTTP ${DENY_CODE}" >&2
  exit 1
fi

log "7. Verifying Grafana datasources, dashboards & live SPIRE/mTLS telemetry"
GRAFANA_PASS="$(kubectl -n observability get secret kube-prometheus-stack-grafana -o jsonpath='{.data.admin-password}' | base64 -d)"

curl -fsS --user "admin:${GRAFANA_PASS}" http://grafana.lab.localhost:8080/api/datasources \
  | python3 -c '
import json, sys
ds = {d["uid"]: d["type"] for d in json.load(sys.stdin)}
print("  Provisioned datasources:", ds)
for req in ("prometheus", "loki", "tempo"):
    assert req in ds, f"Missing datasource {req}"
'

curl -fsS --user "admin:${GRAFANA_PASS}" http://grafana.lab.localhost:8080/api/dashboards/uid/spire-mtls-lab \
  | python3 -c 'import json, sys; d=json.load(sys.stdin); print("  Dashboard loaded:", d["dashboard"]["title"])'

for _ in $(seq 1 5); do
  curl -fsS -o /dev/null http://app.lab.localhost:8080/productpage
done
sleep 5

echo "  -> Prometheus (SPIRE mTLS & Server metrics):"
curl -fsS --user "admin:${GRAFANA_PASS}" \
  --get --data-urlencode 'query=count(istio_requests_total{connection_security_policy="mutual_tls"}) or vector(0)' \
  http://grafana.lab.localhost:8080/api/datasources/proxy/uid/prometheus/api/v1/query \
  | python3 -c 'import json, sys; r=json.load(sys.stdin); print("     istio_requests_total[mutual_tls] series:", r["data"]["result"][0]["value"][1])'

curl -fsS --user "admin:${GRAFANA_PASS}" \
  --get --data-urlencode 'query=count({__name__=~"spire_.*"}) or vector(0)' \
  http://grafana.lab.localhost:8080/api/datasources/proxy/uid/prometheus/api/v1/query \
  | python3 -c 'import json, sys; r=json.load(sys.stdin); print("     spire_* metric series:", r["data"]["result"][0]["value"][1])'

echo "  -> Loki (log labels):"
curl -fsS --user "admin:${GRAFANA_PASS}" \
  http://grafana.lab.localhost:8080/api/datasources/proxy/uid/loki/loki/api/v1/labels \
  | python3 -c 'import json, sys; r=json.load(sys.stdin); print("     labels:", r.get("data", []))'

echo "  -> Tempo (recent traces):"
curl -fsS --user "admin:${GRAFANA_PASS}" \
  'http://grafana.lab.localhost:8080/api/datasources/proxy/uid/tempo/api/search?limit=5' \
  | python3 -c 'import json, sys; r=json.load(sys.stdin); traces=r.get("traces", []); print(f"     traces found: {len(traces)}", [t.get("rootServiceName") for t in traces])'

log "End-to-end SPIFFE/SPIRE STRICT mTLS verification PASSED!"
