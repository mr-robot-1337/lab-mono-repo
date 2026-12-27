#!/usr/bin/env bash
set -euo pipefail

# Installs k3d, kubectl, helm, terraform, terragrunt, and istioctl into INSTALL_DIR (~/.local/bin by default).
# All versions can be pinned via environment variables (e.g., TERRAFORM_VERSION=1.10.5).

INSTALL_DIR="${INSTALL_DIR:-$HOME/.local/bin}"
mkdir -p "$INSTALL_DIR"

OS="$(uname -s | tr '[:upper:]' '[:lower:]')"
ARCH_RAW="$(uname -m)"
case "$ARCH_RAW" in
  x86_64|amd64) ARCH="amd64" ;;
  aarch64|arm64) ARCH="arm64" ;;
  *) echo "Unsupported architecture: $ARCH_RAW" >&2; exit 1 ;;
esac

TMP_DIR="$(mktemp -d)"
trap 'rm -rf "$TMP_DIR"' EXIT

log() { printf "\n==> %s\n" "$*"; }

github_latest_tag() {
  local repo="$1"
  curl -fsSL "https://api.github.com/repos/${repo}/releases/latest" \
    | sed -n 's/.*"tag_name": *"\([^"]*\)".*/\1/p' | head -n 1
}

install_k3d() {
  if command -v k3d >/dev/null 2>&1 && [[ "${FORCE:-0}" != "1" ]]; then
    echo "k3d already installed: $(k3d version | head -n 1)"
    return
  fi
  local ver="${K3D_VERSION:-$(github_latest_tag k3d-io/k3d)}"
  log "Installing k3d ${ver}..."
  curl -fsSL "https://github.com/k3d-io/k3d/releases/download/${ver}/k3d-${OS}-${ARCH}" -o "${INSTALL_DIR}/k3d"
  chmod +x "${INSTALL_DIR}/k3d"
}

install_kubectl() {
  if command -v kubectl >/dev/null 2>&1 && [[ "${FORCE:-0}" != "1" ]]; then
    echo "kubectl already installed: $(kubectl version --client --short 2>/dev/null || kubectl version --client | head -n 1)"
    return
  fi
  local ver="${KUBECTL_VERSION:-$(curl -fsSL https://dl.k8s.io/release/stable.txt)}"
  log "Installing kubectl ${ver}..."
  curl -fsSL "https://dl.k8s.io/release/${ver}/bin/${OS}/${ARCH}/kubectl" -o "${INSTALL_DIR}/kubectl"
  chmod +x "${INSTALL_DIR}/kubectl"
}

install_helm() {
  if command -v helm >/dev/null 2>&1 && [[ "${FORCE:-0}" != "1" ]]; then
    echo "helm already installed: $(helm version --short)"
    return
  fi
  local ver="${HELM_VERSION:-$(github_latest_tag helm/helm)}"
  log "Installing helm ${ver}..."
  curl -fsSL "https://get.helm.sh/helm-${ver}-${OS}-${ARCH}.tar.gz" -o "${TMP_DIR}/helm.tar.gz"
  tar -xzf "${TMP_DIR}/helm.tar.gz" -C "${TMP_DIR}"
  install -m 0755 "${TMP_DIR}/${OS}-${ARCH}/helm" "${INSTALL_DIR}/helm"
}

install_terraform() {
  if command -v terraform >/dev/null 2>&1 && [[ "${FORCE:-0}" != "1" ]]; then
    echo "terraform already installed: $(terraform version | head -n 1)"
    return
  fi
  local ver="${TERRAFORM_VERSION:-}"
  if [[ -z "$ver" ]]; then
    ver="$(curl -fsSL https://checkpoint-api.hashicorp.com/v1/check/terraform \
      | sed -n 's/.*"current_version":"\([^"]*\)".*/\1/p')"
  fi
  log "Installing terraform ${ver}..."
  curl -fsSL "https://releases.hashicorp.com/terraform/${ver}/terraform_${ver}_${OS}_${ARCH}.zip" -o "${TMP_DIR}/terraform.zip"
  python3 -c "import zipfile; zipfile.ZipFile('${TMP_DIR}/terraform.zip').extract('terraform', '${TMP_DIR}')"
  install -m 0755 "${TMP_DIR}/terraform" "${INSTALL_DIR}/terraform"
}

install_terragrunt() {
  if command -v terragrunt >/dev/null 2>&1 && [[ "${FORCE:-0}" != "1" ]]; then
    echo "terragrunt already installed: $(terragrunt --version | head -n 1)"
    return
  fi
  local ver="${TERRAGRUNT_VERSION:-$(github_latest_tag gruntwork-io/terragrunt)}"
  log "Installing terragrunt ${ver}..."
  curl -fsSL "https://github.com/gruntwork-io/terragrunt/releases/download/${ver}/terragrunt_${OS}_${ARCH}" -o "${INSTALL_DIR}/terragrunt"
  chmod +x "${INSTALL_DIR}/terragrunt"
}

install_istioctl() {
  if command -v istioctl >/dev/null 2>&1 && [[ "${FORCE:-0}" != "1" ]]; then
    echo "istioctl already installed: $(istioctl version --remote=false 2>/dev/null || true)"
    return
  fi
  local ver="${ISTIO_VERSION:-$(github_latest_tag istio/istio)}"
  log "Installing istioctl ${ver}..."
  curl -fsSL "https://github.com/istio/istio/releases/download/${ver}/istioctl-${ver}-${OS}-${ARCH}.tar.gz" -o "${TMP_DIR}/istioctl.tar.gz"
  tar -xzf "${TMP_DIR}/istioctl.tar.gz" -C "${TMP_DIR}"
  install -m 0755 "${TMP_DIR}/istioctl" "${INSTALL_DIR}/istioctl"
}

export PATH="${INSTALL_DIR}:${PATH}"

install_k3d
install_kubectl
install_helm
install_terraform
install_terragrunt
install_istioctl

log "Installed tool versions:"
printf "  %-12s %s\n" "k3d" "$(k3d version | head -n 1)"
printf "  %-12s %s\n" "kubectl" "$(kubectl version --client | head -n 1)"
printf "  %-12s %s\n" "helm" "$(helm version --short)"
printf "  %-12s %s\n" "terraform" "$(terraform version | head -n 1)"
printf "  %-12s %s\n" "terragrunt" "$(terragrunt --version | head -n 1)"
printf "  %-12s %s\n" "istioctl" "$(istioctl version --remote=false 2>/dev/null || echo installed)"

if [[ ":${PATH}:" != *":${INSTALL_DIR}:"* ]]; then
  echo ""
  echo "NOTE: Add ${INSTALL_DIR} to your shell PATH:"
  echo "  export PATH=\"${INSTALL_DIR}:\$PATH\""
fi
