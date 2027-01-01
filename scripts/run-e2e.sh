#!/usr/bin/env bash
set -euo pipefail

export PATH="$HOME/.local/share/mise/shims:$HOME/.local/bin:$PATH"
if [[ -z "${DOCKER_HOST:-}" && -S "/run/user/$(id -u)/docker.sock" ]]; then
  export DOCKER_HOST="unix:///run/user/$(id -u)/docker.sock"
fi

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
KUBECONFIG_PATH="${KUBECONFIG:-${ROOT_DIR}/.state/kubeconfig-local.yaml}"
KVM_KUBECONFIG_PATH="${KVM_KUBECONFIG:-${ROOT_DIR}/.state/kubeconfig-kvm.yaml}"
CA_CERT_PATH="${ROOT_DIR}/.state/lab-ingress-ca.crt"
REPORT_DIR="${REPORT_DIR:-${ROOT_DIR}/.state/playwright-report}"
SCREENSHOTS_DIR="${SCREENSHOTS_DIR:-${ROOT_DIR}/docs/screenshots}"

MODE="core"
EXTRA_ARGS=()
while [[ $# -gt 0 ]]; do
  case "$1" in
    --mode)
      MODE="$2"
      shift 2
      ;;
    --)
      shift
      EXTRA_ARGS+=("$@")
      break
      ;;
    *)
      EXTRA_ARGS+=("$1")
      shift
      ;;
  esac
done

if [[ ! -f "$KUBECONFIG_PATH" ]]; then
  echo "ERROR: k3d kubeconfig not found at ${KUBECONFIG_PATH}. Run 'make up' first." >&2
  exit 1
fi
if [[ ! -r "$CA_CERT_PATH" ]]; then
  echo "ERROR: Lab Ingress CA not found at ${CA_CERT_PATH}. Run 'make up' first." >&2
  exit 1
fi

# Build cached Playwright E2E image (tagged by Dockerfile + requirements.txt SHA)
DOCKERFILE_HASH="$(cat "${ROOT_DIR}/tests/e2e/Dockerfile" "${ROOT_DIR}/tests/e2e/requirements.txt" | sha256sum | awk '{print substr($1,1,12)}')"
E2E_IMAGE="lab-playwright-e2e:${DOCKERFILE_HASH}"
if ! docker image inspect "$E2E_IMAGE" >/dev/null 2>&1; then
  echo "==> Building cached Playwright E2E container image (${E2E_IMAGE})..."
  docker build -t "$E2E_IMAGE" "${ROOT_DIR}/tests/e2e"
fi

# Fetch lab credentials dynamically from Kubernetes Secrets / RBAC (never stored on disk)
GRAFANA_SECRET="$(kubectl --kubeconfig "$KUBECONFIG_PATH" -n observability get secret kube-prometheus-stack-grafana -o jsonpath='{.data.admin-password}' | base64 -d)"
ARGOCD_SECRET="$(kubectl --kubeconfig "$KUBECONFIG_PATH" -n argocd get secret argocd-initial-admin-secret -o jsonpath='{.data.password}' | base64 -d)"
HEADLAMP_TOKEN="$(kubectl --kubeconfig "$KUBECONFIG_PATH" create token headlamp-admin -n headlamp --duration=1h)"

LB_IP="$(docker inspect -f '{{range .NetworkSettings.Networks}}{{.IPAddress}}{{end}}' k3d-local-serverlb)"
if [[ -z "$LB_IP" ]]; then
  echo "ERROR: Could not resolve k3d-local-serverlb IP on network k3d-local." >&2
  exit 1
fi

KVM_ENABLED="0"
if [[ "$MODE" == "kvm" || "$MODE" == "all" ]]; then
  KVM_ENABLED="1"
elif [[ -f "$KVM_KUBECONFIG_PATH" ]] && kubectl --kubeconfig "$KVM_KUBECONFIG_PATH" get nodes --request-timeout=3s >/dev/null 2>&1; then
  KVM_ENABLED="1"
fi

PYTEST_MARKER_ARGS=()
case "$MODE" in
  core)
    PYTEST_MARKER_ARGS=(-m "not kvm and not screenshots")
    ;;
  kvm)
    PYTEST_MARKER_ARGS=(-m "kvm")
    ;;
  all)
    PYTEST_MARKER_ARGS=(-m "not screenshots")
    ;;
  screenshots)
    PYTEST_MARKER_ARGS=(-m "screenshots")
    ;;
  *)
    echo "ERROR: Unknown --mode '${MODE}' (expected: core, kvm, all, screenshots)" >&2
    exit 1
    ;;
esac

mkdir -p "$REPORT_DIR"
chmod -R a+rwx "$REPORT_DIR" 2>/dev/null || true

echo "==> Running Playwright E2E suite (mode=${MODE}, kvm=${KVM_ENABLED}, target=${LB_IP})..."

docker run --rm --network k3d-local \
  --add-host "app.lab.localhost:127.0.0.1" \
  --add-host "grafana.lab.localhost:127.0.0.1" \
  --add-host "kiali.lab.localhost:127.0.0.1" \
  --add-host "headlamp.lab.localhost:127.0.0.1" \
  --add-host "argocd.lab.localhost:127.0.0.1" \
  --add-host "tornjak.lab.localhost:127.0.0.1" \
  --add-host "tornjak-api.lab.localhost:127.0.0.1" \
  --add-host "kubevirt.lab.localhost:127.0.0.1" \
  -e TARGET_HOST="${LB_IP}" \
  -e TARGET_HTTP_PORT=80 \
  -e TARGET_HTTPS_PORT=443 \
  -e LOCAL_HTTP_PORT=8080 \
  -e LOCAL_HTTPS_PORT=8443 \
  -e LAB_DOMAIN="lab.localhost" \
  -e GRAFANA_ADMIN_SECRET="${GRAFANA_SECRET}" \
  -e ARGOCD_ADMIN_SECRET="${ARGOCD_SECRET}" \
  -e HEADLAMP_TOKEN="${HEADLAMP_TOKEN}" \
  -e LAB_CA_CERT="/certs/lab-ingress-ca.crt" \
  -e NODE_EXTRA_CA_CERTS="/certs/lab-ingress-ca.crt" \
  -e REPORT_DIR="/out/report" \
  -e SCREENSHOTS_DIR="/screenshots" \
  -e KVM_ENABLED="${KVM_ENABLED}" \
  -v "${ROOT_DIR}/tests/e2e:/tests:ro" \
  -v "${CA_CERT_PATH}:/certs/lab-ingress-ca.crt:ro" \
  -v "${REPORT_DIR}:/out/report" \
  -v "${SCREENSHOTS_DIR}:/screenshots" \
  "$E2E_IMAGE" \
  bash -euo pipefail -c '
    cp /certs/lab-ingress-ca.crt /usr/local/share/ca-certificates/lab-ingress-ca.crt
    update-ca-certificates >/dev/null
    mkdir -p "$HOME/.pki/nssdb"
    certutil -d sql:"$HOME/.pki/nssdb" -N --empty-password 2>/dev/null || true
    certutil -d sql:"$HOME/.pki/nssdb" -A -t "C,," -n "Lab-Ingress-CA" -i /certs/lab-ingress-ca.crt
    pytest -o cache_dir=/tmp/pytest_cache --html=/out/report/index.html --self-contained-html "$@"
  ' -- "${PYTEST_MARKER_ARGS[@]}" "${EXTRA_ARGS[@]}"

echo "==> Playwright HTML report written to: ${REPORT_DIR}/index.html"
