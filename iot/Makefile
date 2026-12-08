# Inception-of-Things (login elel-yak). "make" runs everything.
#   make p3 REPO=elel-yak-iot_01   use another GitOps repository name

SHELL := /bin/sh
.DEFAULT_GOAL := all

# Tools, boxes and VMs live in /goinfre on 42 machines (home is too small).
GOINFRE := /goinfre/$(or $(USER),$(shell id -un))
export IOT_HOME ?= $(if $(wildcard $(GOINFRE)),$(GOINFRE)/iot,$(HOME)/.iot)
export VAGRANT_HOME ?= $(IOT_HOME)/vagrant.d
export PATH := $(IOT_HOME)/bin:$(PATH)
ifdef REPO
export REPO
endif

.PHONY: all help setup p1 p2 p3 p3-sync p3-v1 p3-v2 ui shell bonus bonus-v1 \
	bonus-v2 check clean clean-p1 clean-p2 clean-p3 clean-bonus

all: ## setup, then p1, p2 and p3 in order (p2 and p3 stay running)
	$(MAKE) setup
	$(MAKE) p1
	$(MAKE) p2
	$(MAKE) p3

help: ## list the commands
	@awk -F':.*## ' '/^[a-zA-Z0-9-]+:.*## / { printf "  make %-12s %s\n", $$1, $$2 }' $(MAKEFILE_LIST)

setup: ## install the tools and prepare the GitOps repository
	./scripts/host-setup.sh
	./p3/scripts/repo.sh

p1: clean-p2 ## part 1: K3s server + agent (removes the p2 VM)
	./scripts/host-setup.sh
	cd p1 && vagrant up
	cd p1 && vagrant ssh elel-yakS -c 'timeout 120 sh -c "until kubectl get node elel-yaksw >/dev/null 2>&1; do sleep 2; done" && kubectl wait --for=condition=Ready node --all --timeout=180s && kubectl get nodes -o wide'

p2: clean-p1 ## part 2: three apps behind an Ingress (removes the p1 VMs)
	./scripts/host-setup.sh
	cd p2 && vagrant up

p3: ## part 3: install tools, k3d cluster, Argo CD
	./p3/scripts/install.sh
	./p3/scripts/setup.sh

p3-sync: ## reset the GitOps repository to p3/confs/gitops
	./p3/scripts/gitops.sh sync

p3-v1: ## deploy version 1 through git
	./p3/scripts/gitops.sh v1

p3-v2: ## deploy version 2 through git
	./p3/scripts/gitops.sh v2

ui: ## Argo CD password, then UI on https://localhost:8080
	@printf 'user: admin\npassword: '
	@kubectl -n argocd get secret argocd-initial-admin-secret -o jsonpath='{.data.password}' | base64 -d
	@printf '\n'
	kubectl -n argocd port-forward svc/argocd-server 8080:443

shell: ## open a shell where vagrant, kubectl and k3d are ready
	@echo "type 'exit' to leave"
	@exec $${SHELL_BIN:-bash}

bonus: ## bonus: local GitLab, Argo CD reads from it (needs p3)
	./bonus/scripts/install.sh
	./bonus/scripts/setup.sh

bonus-v1: ## deploy version 1 through GitLab
	./bonus/scripts/setup.sh v1

bonus-v2: ## deploy version 2 through GitLab
	./bonus/scripts/setup.sh v2

check: ## static checks, nothing is started
	./scripts/check

clean-p1: ## destroy the p1 VMs
	@if [ -d p1/.vagrant ]; then cd p1 && vagrant destroy -f; fi

clean-p2: ## destroy the p2 VM
	@if [ -d p2/.vagrant ]; then cd p2 && vagrant destroy -f; fi

clean-p3: ## delete the k3d cluster (GitLab included)
	@if command -v k3d >/dev/null 2>&1 && k3d cluster list iot >/dev/null 2>&1; then k3d cluster delete iot; fi
	rm -rf .tmp

clean-bonus: ## remove only GitLab from the cluster
	-helm uninstall gitlab -n gitlab
	-kubectl delete namespace gitlab --ignore-not-found

clean: clean-p1 clean-p2 clean-p3 ## remove everything the lab created
