SHELL := /usr/bin/env bash
export PATH := $(HOME)/.local/bin:$(PATH)
ifeq ($(DOCKER_HOST),)
  ifneq ($(wildcard /run/user/$(shell id -u)/docker.sock),)
    export DOCKER_HOST := unix:///run/user/$(shell id -u)/docker.sock
  endif
endif

STACK_DIR := live/local
KUBECONFIG_PATH := $(CURDIR)/.state/kubeconfig-local.yaml

.PHONY: help bootstrap stack-generate test fmt up plan down clean status verify urls headlamp-token

help: ## Show available targets
	@grep -E '^[a-zA-Z_-]+:.*?## .*$$' $(MAKEFILE_LIST) | awk 'BEGIN {FS = ":.*?## "}; {printf "  \033[36m%-16s\033[0m %s\n", $$1, $$2}'

bootstrap: ## Install pinned lab CLI tools into ~/.local/bin
	@bash scripts/install-tools.sh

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

down: stack-generate ## Destroy the full stack cleanly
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
	@echo "Grafana:  http://grafana.lab.localhost:8080  (admin / lab-admin)"
	@echo "Kiali:    http://kiali.lab.localhost:8080"
	@echo "Headlamp: http://headlamp.lab.localhost:8080 (run 'make headlamp-token' for login token)"
	@echo "Demo App: http://app.lab.localhost:8080/productpage"

headlamp-token: ## Generate a 24h bearer token for Headlamp UI login
	@KUBECONFIG=$(KUBECONFIG_PATH) kubectl create token headlamp-admin -n headlamp --duration=24h
