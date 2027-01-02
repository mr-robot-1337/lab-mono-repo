#!/usr/bin/env bash
set -euo pipefail

export PATH="$HOME/.local/share/mise/shims:$HOME/.local/bin:$PATH"
ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

log() { printf "\n==> %s\n" "$*"; }

log "1. Checking Terraform formatting across modules/"
terraform fmt -check -recursive "${ROOT_DIR}/modules"

log "2. Linting and rendering local Helm charts"
for chart in \
  "${ROOT_DIR}/modules/spire/charts/spire-identities" \
  "${ROOT_DIR}/modules/istio-ambient/charts/istio-ingress-gateway" \
  "${ROOT_DIR}/modules/mesh-security/charts/mesh-security" \
  "${ROOT_DIR}/modules/observability/charts/observability-extras" \
  "${ROOT_DIR}/modules/kiali/charts/kiali-route" \
  "${ROOT_DIR}/modules/headlamp/charts/headlamp-route" \
  "${ROOT_DIR}/modules/argocd/charts/argocd-route" \
  "${ROOT_DIR}/modules/demo-app/charts/demo-mesh-app" \
  "${ROOT_DIR}/modules/kubevirt/charts/kubevirt-workloads" \
  "${ROOT_DIR}/modules/tetragon/charts/tetragon-policies" \
  "${ROOT_DIR}/modules/kvm-bridge/charts/kvm-bridge-k3d"; do
  echo "  -> helm lint $(basename "$chart")"
  helm lint "$chart"
  helm template test-release "$chart" >/dev/null
done

log "3. Running native Terraform unit tests (terraform test) on every module"
for mod in \
  k3d-cluster \
  gateway-api-crds \
  spire \
  istio-ambient \
  mesh-security \
  observability \
  trivy-operator \
  kiali \
  headlamp \
  argocd \
  demo-app \
  libvirt-k3s-cluster \
  kubevirt \
  tetragon \
  kvm-bridge; do
  echo "  -> testing modules/${mod}"
  (
    cd "${ROOT_DIR}/modules/${mod}"
    terraform init -backend=false -input=false -upgrade >/dev/null
    terraform validate
    terraform test
  )
done

log "4. Generating Terragrunt stacks and verifying all units (live/local & live/local-kvm)"
(
  cd "${ROOT_DIR}/live/local"
  terragrunt stack generate
)
(
  cd "${ROOT_DIR}/live/local-kvm"
  terragrunt stack generate
)

for unit in 00-cluster 10-gateway-api 15-spire 20-istio-ambient 30-observability 35-trivy-operator 40-kiali 45-headlamp 46-argocd 50-demo-app 60-mesh-security; do
  unit_dir="${ROOT_DIR}/live/local/.terragrunt-stack/${unit}"
  if [[ ! -f "${unit_dir}/terragrunt.hcl" ]]; then
    echo "ERROR: Missing generated unit ${unit_dir}/terragrunt.hcl" >&2
    exit 1
  fi
  echo "  -> verified generated unit live/local/${unit}"
done

for unit in 00-kvm-cluster 10-kubevirt 15-tetragon 20-kvm-bridge; do
  unit_dir="${ROOT_DIR}/live/local-kvm/.terragrunt-stack/${unit}"
  if [[ ! -f "${unit_dir}/terragrunt.hcl" ]]; then
    echo "ERROR: Missing generated unit ${unit_dir}/terragrunt.hcl" >&2
    exit 1
  fi
  echo "  -> verified generated unit live/local-kvm/${unit}"
done

log "5. Validating Terragrunt HCL formatting and running stack-wide validate"
(
  cd "${ROOT_DIR}/live/local"
  terragrunt hcl fmt --check
  terragrunt stack run --non-interactive -- init -upgrade
  terragrunt stack run validate --non-interactive
)
(
  cd "${ROOT_DIR}/live/local-kvm"
  terragrunt hcl fmt --check
  terragrunt stack run --non-interactive -- init -upgrade
  terragrunt stack run validate --non-interactive
)

log "6. Running Betterleaks password & secret scan"
bash "${ROOT_DIR}/scripts/scan-secrets.sh"

log "7. Checking GitHub-Mobile diagram compatibility (no inline Mermaid blocks in docs; all .mmd pre-rendered to .png)"
bash -n "${ROOT_DIR}/scripts/render-diagrams.sh"
inline_mermaid=$(grep -rnE '^```mermaid' "${ROOT_DIR}/README.md" "${ROOT_DIR}/docs" --include='*.md' || true)
if [[ -n "$inline_mermaid" ]]; then
  echo "ERROR: Found inline Mermaid code blocks in Markdown (breaks GitHub Mobile app):" >&2
  echo "$inline_mermaid" >&2
  echo "Move diagram sources to docs/diagrams/<name>.mmd, run 'make diagrams', and embed the PNG image instead." >&2
  exit 1
fi
for mmd in "${ROOT_DIR}"/docs/diagrams/*.mmd; do
  [[ -e "$mmd" ]] || continue
  png="${mmd%.mmd}.png"
  if [[ ! -s "$png" ]]; then
    echo "ERROR: Missing pre-rendered diagram ${png} for ${mmd}. Run 'make diagrams'." >&2
    exit 1
  fi
  echo "  -> verified pre-rendered diagram $(basename "$png")"
done

log "8. Testing and running host KVM/libvirt forwarding check (iptables-legacy virbr+)"
bash -n "${ROOT_DIR}/scripts/check-kvm-host.sh"
bash "${ROOT_DIR}/scripts/check-kvm-host.sh" --mode self-test
bash "${ROOT_DIR}/scripts/check-kvm-host.sh" --mode warn

log "9. Checking Playwright E2E runner, benchmark script, and test suite syntax"
bash -n "${ROOT_DIR}/scripts/run-e2e.sh"
python3 -m py_compile "${ROOT_DIR}/scripts/bench-pqc.py" "${ROOT_DIR}"/tests/e2e/*.py
echo "  -> verified scripts/run-e2e.sh, scripts/bench-pqc.py, and $(ls -1 "${ROOT_DIR}"/tests/e2e/*.py | wc -l) Playwright Python modules"

log "All unit tests, secret scans, and static validations PASSED!"
