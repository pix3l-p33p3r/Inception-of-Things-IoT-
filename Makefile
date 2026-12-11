# Inception-of-Things. `make` prints the commands.

.POSIX:
.PHONY: all build \
	p1 p1-test p2 p2-test p3 p3-install p3-sync p3-v1 p3-v2 p3-test \
	bonus bonus-install bonus-test check \
	clean clean-p1 clean-p2 clean-p3 clean-bonus clean-lab fclean

all:
	@printf '%s\n' \
		'Inception-of-Things (login elel-yak)' \
		'' \
		'make build         - headless lab VM (sudo). SSH in, then run p1/p2/p3/bonus' \
		'make p1            - cd p1 && vagrant up   (elel-yakS + elel-yakSW), then ~/.kube/config' \
		'make p1-test       - hostname, ip a, k3s, kubectl get nodes -o wide' \
		'make p2            - cd p2 && vagrant up   (elel-yakS, three apps), then ~/.kube/config' \
		'make p2-test       - Host curls for app1, app2, app3, plus replicas and ingress' \
		'make p3-install    - docker, k3d, kubectl, helm, argocd CLI' \
		'make p3            - k3d cluster + Argo CD + wil42/playground' \
		'make p3-sync       - copy p3/confs/gitops to github.com/pix3l-p33p3r/elel-yak-iot and push' \
		'make p3-v1 / p3-v2 - flip the image tag in gitops and push (Argo syncs)' \
		'make p3-test       - namespaces argocd and dev, the dev pod, curl :8888' \
		'make bonus-install - latest GitLab CE (official image) in namespace gitlab' \
		'make bonus         - public GitLab project + point Argo at it' \
		'make bonus-test    - gitlab pod, Argo CD source, curl :8888' \
		'make check         - static checks (YAML / Vagrantfile / layout)' \
		'make clean         - destroy host p1/p2 VMs and the host k3d/gitlab, if any' \
		'make fclean        - clean plus the lab VM (everything)'

# Boot the lab and open the shell. A second run opens the shell again.
build:
	cd bonus && ../scripts/vg up && ../scripts/vg ssh

p1:
	cd p1 && ../scripts/vg up
	./scripts/kubeconfig p1

p1-test:
	./scripts/correct p1

p2:
	cd p2 && ../scripts/vg up
	./scripts/kubeconfig p2

p2-test:
	./scripts/correct p2

p3-install:
	./p3/scripts/install.sh

p3: p3-install
	./p3/scripts/setup.sh

p3-sync:
	./p3/scripts/push-gitops.sh

p3-v1:
	./p3/scripts/switch-version.sh v1

p3-v2:
	./p3/scripts/switch-version.sh v2

p3-test:
	./scripts/correct p3

bonus-install:
	./bonus/scripts/install.sh

bonus: bonus-install
	./bonus/scripts/setup.sh

bonus-test:
	./scripts/correct bonus

check:
	./scripts/check

clean-p1:
	./scripts/destroy-part p1

clean-p2:
	./scripts/destroy-part p2

clean-p3:
	@if command -v k3d >/dev/null 2>&1; then k3d cluster delete iot; fi

clean-lab:
	cd bonus && ../scripts/vg destroy -f

clean-bonus:
	@if command -v kubectl >/dev/null 2>&1; then \
		kubectl delete -f bonus/confs/gitlab.yaml --ignore-not-found; \
		kubectl delete namespace gitlab --ignore-not-found; \
	fi

clean: clean-p1 clean-p2 clean-p3 clean-bonus

fclean: clean-lab clean
