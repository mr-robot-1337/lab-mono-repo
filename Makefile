SHELL := /usr/bin/env bash
export PATH := $(HOME)/.local/share/mise/shims:$(HOME)/.local/bin:$(PATH)
ifeq ($(DOCKER_HOST),)
  ifneq ($(wildcard /run/user/$(shell id -u)/docker.sock),)
    export DOCKER_HOST := unix:///run/user/$(shell id -u)/docker.sock
  endif
endif

STACK_DIR := live/local
KVM_STACK_DIR := live/local-kvm
KUBECONFIG_PATH := $(CURDIR)/.state/kubeconfig-local.yaml
KVM_KUBECONFIG_PATH := $(CURDIR)/.state/kubeconfig-kvm.yaml

.PHONY: help bootstrap lock hooks secrets diagrams stack-generate test fmt up plan down down-graceful clean status cves verify e2e e2e-kvm e2e-all screenshots bench-pqc urls kubeconfig k9s grafana-password headlamp-token argocd-password kvm-stack-generate kvm-plan kvm-up kvm-down kvm-status kvm-kubeconfig kvm-k9s kvm-verify

help: ## Show available targets
	@grep -E '^[a-zA-Z0-9_-]+:.*?## .*$$' $(MAKEFILE_LIST) | awk 'BEGIN {FS = ":.*?## "}; {printf "  \033[36m%-18s\033[0m %s\n", $$1, $$2}'

bootstrap: ## Install mise (if needed), install all checksum-verified tools from mise.lock, and enable git secret-scanning hooks
	@if ! command -v mise >/dev/null 2>&1; then \
		curl -fsSL https://mise.run | sh; \
	fi
	@mise trust
	@mise install --locked
	@$(MAKE) hooks

lock: ## Refresh mise.lock SHA-256 checksums for linux-x64 and linux-arm64
	@mise lock --platform linux-x64,linux-arm64

hooks: ## Configure Git to use repository pre-commit hooks (.githooks/pre-commit with betterleaks)
	@chmod +x .githooks/pre-commit
	@git config core.hooksPath .githooks
	@echo "Git hooks enabled (core.hooksPath=.githooks)."

secrets: ## Run Betterleaks password & secret scan + detection self-test
	@bash scripts/scan-secrets.sh

diagrams: ## Pre-render docs/diagrams/*.mmd Mermaid sources to GitHub-Mobile-compatible PNGs
	@bash scripts/render-diagrams.sh

fmt: ## Format Terraform and Terragrunt HCL files
	@terraform fmt -recursive modules/
	@terragrunt hcl fmt

stack-generate: ## Materialize the Terragrunt stack units under live/local/.terragrunt-stack
	@cd $(STACK_DIR) && terragrunt stack generate

test: ## Run all Terraform module unit tests, Helm chart lints, and Terragrunt stack validation
	@bash scripts/run-unit-tests.sh

plan: stack-generate ## Run Terragrunt stack plan across all units
	@cd $(STACK_DIR) && terragrunt stack run plan --non-interactive

up: stack-generate ## Deploy the full k3s + Istio Ambient + Grafana LGTM + Kiali stack
	@cd $(STACK_DIR) && terragrunt stack run apply --non-interactive

down: ## Fast local teardown (~3s): delete the k3d cluster and reset local Terraform state
	@if k3d cluster list --no-headers 2>/dev/null | awk '{print $$1}' | grep -qx "local"; then \
		k3d cluster delete local; \
	else \
		echo "k3d cluster 'local' not running."; \
	fi
	@rm -rf .state/k3d-local.yaml $(KUBECONFIG_PATH) .tfstate/local

down-graceful: stack-generate ## Full reverse-DAG Terragrunt destroy across all units (slower; tests Terraform destroy paths)
	@cd $(STACK_DIR) && terragrunt stack run destroy --non-interactive

clean: ## Remove generated Terragrunt stack caches and local k3d state (preserves live/local-kvm state)
	@cd $(STACK_DIR) && terragrunt stack clean || true
	@cd $(KVM_STACK_DIR) && terragrunt stack clean || true
	@rm -rf .state/k3d-local.yaml $(KUBECONFIG_PATH) .tfstate/local live/local/.terragrunt-stack live/local-kvm/.terragrunt-stack

status: ## Show cluster nodes, pods, gateways, and ambient workloads
	@KUBECONFIG=$(KUBECONFIG_PATH) kubectl get nodes -o wide
	@echo ""
	@KUBECONFIG=$(KUBECONFIG_PATH) kubectl get pods -A
	@echo ""
	@KUBECONFIG=$(KUBECONFIG_PATH) kubectl get gateways,httproutes -A

cves: ## Show Trivy Operator VulnerabilityReport CVE counts per namespace and image
	@test -f $(KUBECONFIG_PATH) || (echo "ERROR: $(KUBECONFIG_PATH) not found. Run 'make up' first." >&2; exit 1)
	@KUBECONFIG=$(KUBECONFIG_PATH) kubectl get vulnerabilityreports -A -o json \
		| jq -r '.items[] | "\(.metadata.namespace)\t\(.report.artifact.repository):\(.report.artifact.tag)\tCRIT=\(.report.summary.criticalCount)\tHIGH=\(.report.summary.highCount)\tMED=\(.report.summary.mediumCount)\tLOW=\(.report.summary.lowCount)"' \
		| sort -u \
		| (column -t -s $$'\t' 2>/dev/null || cat)

verify: ## Run end-to-end verification against the live lab cluster
	@KUBECONFIG=$(KUBECONFIG_PATH) bash scripts/verify-lab.sh

e2e: ## Run Playwright browser E2E tests against live k3d lab over CA-verified PQC HTTPS (:8443)
	@KUBECONFIG=$(KUBECONFIG_PATH) KVM_KUBECONFIG=$(KVM_KUBECONFIG_PATH) bash scripts/run-e2e.sh --mode core

e2e-kvm: ## Run Playwright browser E2E tests for hybrid KVM (KubeVirt Manager, Argo CD multi-cluster, Tetragon)
	@KUBECONFIG=$(KUBECONFIG_PATH) KVM_KUBECONFIG=$(KVM_KUBECONFIG_PATH) bash scripts/run-e2e.sh --mode kvm

e2e-all: ## Run all Playwright browser E2E tests (core k3d + hybrid KVM)
	@KUBECONFIG=$(KUBECONFIG_PATH) KVM_KUBECONFIG=$(KVM_KUBECONFIG_PATH) bash scripts/run-e2e.sh --mode all

screenshots: ## Refresh README screenshots from live clusters via Playwright
	@KUBECONFIG=$(KUBECONFIG_PATH) KVM_KUBECONFIG=$(KVM_KUBECONFIG_PATH) bash scripts/run-e2e.sh --mode screenshots

bench-pqc: ## Benchmark PQC (X25519MLKEM768) vs classical TLS 1.3 (X25519, P-384) against the live lab
	@KUBECONFIG=$(KUBECONFIG_PATH) python3 scripts/bench-pqc.py --output .state/pqc-bench-results.json

urls: ## Print local lab access URLs
	@echo "Grafana:           http://grafana.lab.localhost:8080   | https://grafana.lab.localhost:8443   (admin / make grafana-password)"
	@echo "  Security Posture: https://grafana.lab.localhost:8443/d/security-posture-lab (Trivy CVEs & Tetragon eBPF)"
	@echo "  PQC TLS 1.3:      https://grafana.lab.localhost:8443/d/pqc-tls-overview"
	@echo "  SPIRE & mTLS:     https://grafana.lab.localhost:8443/d/spire-mtls-lab"
	@echo "  KubeVirt KVM:     https://grafana.lab.localhost:8443/d/kubevirt-hybrid-kvm"
	@echo "Kiali:             http://kiali.lab.localhost:8080     | https://kiali.lab.localhost:8443"
	@echo "Headlamp:          http://headlamp.lab.localhost:8080  | https://headlamp.lab.localhost:8443  (make headlamp-token)"
	@echo "Argo CD:           http://argocd.lab.localhost:8080    | https://argocd.lab.localhost:8443    (admin / make argocd-password)"
	@echo "Tornjak:           http://tornjak.lab.localhost:8080   | https://tornjak.lab.localhost:8443   (SPIRE UI)"
	@echo "KubeVirt Manager:  http://kubevirt.lab.localhost:8080  | https://kubevirt.lab.localhost:8443  (Hybrid KVM UI)"
	@echo "Demo App:          http://app.lab.localhost:8080/productpage | https://app.lab.localhost:8443/productpage"

kubeconfig: ## Print 'export KUBECONFIG=...' for the k3d cluster (usage: eval "$(make kubeconfig)")
	@test -f $(KUBECONFIG_PATH) || (echo "ERROR: $(KUBECONFIG_PATH) not found. Run 'make up' first." >&2; exit 1)
	@echo "export KUBECONFIG=$(KUBECONFIG_PATH)"

k9s: ## Launch k9s against the local k3d cluster
	@test -f $(KUBECONFIG_PATH) || (echo "ERROR: $(KUBECONFIG_PATH) not found. Run 'make up' first." >&2; exit 1)
	@KUBECONFIG=$(KUBECONFIG_PATH) k9s

grafana-password: ## Print the Grafana admin password from Kubernetes Secret
	@KUBECONFIG=$(KUBECONFIG_PATH) kubectl -n observability get secret kube-prometheus-stack-grafana -o jsonpath='{.data.admin-password}' | base64 -d; echo ""

headlamp-token: ## Generate a 24h bearer token for Headlamp UI login
	@KUBECONFIG=$(KUBECONFIG_PATH) kubectl create token headlamp-admin -n headlamp --duration=24h

argocd-password: ## Print the initial Argo CD admin password
	@KUBECONFIG=$(KUBECONFIG_PATH) kubectl -n argocd get secret argocd-initial-admin-secret -o jsonpath='{.data.password}' | base64 -d; echo ""

kvm-stack-generate: ## Materialize the hybrid KVM Terragrunt stack under live/local-kvm/.terragrunt-stack
	@cd $(KVM_STACK_DIR) && terragrunt stack generate

kvm-plan: kvm-stack-generate ## Run Terragrunt stack plan across all hybrid KVM units
	@cd $(KVM_STACK_DIR) && terragrunt stack run plan --non-interactive

kvm-up: kvm-stack-generate ## Deploy the 2-node libvirt KVM native K3s + KubeVirt + Phase 2 bridge stack
	@bash scripts/check-kvm-host.sh --mode preflight
	@cd $(KVM_STACK_DIR) && terragrunt stack run apply --non-interactive

kvm-down: kvm-stack-generate ## Destroy the hybrid KVM VMs, libvirt network/pool, and Phase 2 bridge resources
	@cd $(KVM_STACK_DIR) && terragrunt stack run destroy --non-interactive
	@rm -f $(KVM_KUBECONFIG_PATH) $(CURDIR)/.state/id_ed25519_kvm

kvm-status: ## Show hybrid KVM cluster nodes, KubeVirt components, and VirtualMachines
	@KUBECONFIG=$(KVM_KUBECONFIG_PATH) kubectl get nodes -o wide
	@echo ""
	@KUBECONFIG=$(KVM_KUBECONFIG_PATH) kubectl -n kubevirt get kv,pods
	@echo ""
	@KUBECONFIG=$(KVM_KUBECONFIG_PATH) kubectl get vm,vmi -A -o wide

kvm-kubeconfig: ## Print 'export KUBECONFIG=...' for the hybrid KVM cluster (usage: eval "$(make kvm-kubeconfig)")
	@test -f $(KVM_KUBECONFIG_PATH) || (echo "ERROR: $(KVM_KUBECONFIG_PATH) not found. Run 'make kvm-up' first." >&2; exit 1)
	@echo "export KUBECONFIG=$(KVM_KUBECONFIG_PATH)"

kvm-k9s: ## Launch k9s against the hybrid KVM KubeVirt cluster
	@test -f $(KVM_KUBECONFIG_PATH) || (echo "ERROR: $(KVM_KUBECONFIG_PATH) not found. Run 'make kvm-up' first." >&2; exit 1)
	@KUBECONFIG=$(KVM_KUBECONFIG_PATH) k9s

kvm-verify: ## Verify Nested KVM, live VM migration, KubeVirt UI, Argo CD cluster, and Grafana metrics
	@KVM_KUBECONFIG=$(KVM_KUBECONFIG_PATH) K3D_KUBECONFIG=$(KUBECONFIG_PATH) bash scripts/verify-kvm.sh
