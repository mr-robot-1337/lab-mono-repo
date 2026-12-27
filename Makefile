SHELL := /usr/bin/env bash
export PATH := $(HOME)/.local/share/mise/shims:$(HOME)/.local/bin:$(PATH)
ifeq ($(DOCKER_HOST),)
  ifneq ($(wildcard /run/user/$(shell id -u)/docker.sock),)
    export DOCKER_HOST := unix:///run/user/$(shell id -u)/docker.sock
  endif
endif

STACK_DIR := live/local
KUBECONFIG_PATH := $(CURDIR)/.state/kubeconfig-local.yaml

.PHONY: help bootstrap lock hooks secrets stack-generate test fmt up plan down down-graceful clean status verify urls grafana-password headlamp-token argocd-password

help: ## Show available targets
	@grep -E '^[a-zA-Z_-]+:.*?## .*$$' $(MAKEFILE_LIST) | awk 'BEGIN {FS = ":.*?## "}; {printf "  \033[36m%-16s\033[0m %s\n", $$1, $$2}'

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
	@rm -rf .state .tfstate

down-graceful: stack-generate ## Full reverse-DAG Terragrunt destroy across all units (slower; tests Terraform destroy paths)
	@cd $(STACK_DIR) && terragrunt stack run destroy --non-interactive

clean: ## Remove generated Terragrunt stack cache and local state
	@cd $(STACK_DIR) && terragrunt stack clean || true
	@rm -rf .state .tfstate live/local/.terragrunt-stack

status: ## Show cluster nodes, pods, gateways, and ambient workloads
	@KUBECONFIG=$(KUBECONFIG_PATH) kubectl get nodes -o wide
	@echo ""
	@KUBECONFIG=$(KUBECONFIG_PATH) kubectl get pods -A
	@echo ""
	@KUBECONFIG=$(KUBECONFIG_PATH) kubectl get gateways,httproutes -A

verify: ## Run end-to-end verification against the live lab cluster
	@KUBECONFIG=$(KUBECONFIG_PATH) bash scripts/verify-lab.sh

urls: ## Print local lab access URLs
	@echo "Grafana:  http://grafana.lab.localhost:8080  (admin / run 'make grafana-password')"
	@echo "Kiali:    http://kiali.lab.localhost:8080"
	@echo "Headlamp: http://headlamp.lab.localhost:8080 (run 'make headlamp-token' for login token)"
	@echo "Argo CD:  http://argocd.lab.localhost:8080   (admin / run 'make argocd-password')"
	@echo "Tornjak:  http://tornjak.lab.localhost:8080  (SPIRE Identity Management UI)"
	@echo "Demo App: http://app.lab.localhost:8080/productpage"

grafana-password: ## Print the Grafana admin password from Kubernetes Secret
	@KUBECONFIG=$(KUBECONFIG_PATH) kubectl -n observability get secret kube-prometheus-stack-grafana -o jsonpath='{.data.admin-password}' | base64 -d; echo ""

headlamp-token: ## Generate a 24h bearer token for Headlamp UI login
	@KUBECONFIG=$(KUBECONFIG_PATH) kubectl create token headlamp-admin -n headlamp --duration=24h

argocd-password: ## Print the initial Argo CD admin password
	@KUBECONFIG=$(KUBECONFIG_PATH) kubectl -n argocd get secret argocd-initial-admin-secret -o jsonpath='{.data.password}' | base64 -d; echo ""
