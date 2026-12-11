# Inception-of-Things — document the commands, do not hide them.

.POSIX:
.PHONY: help all p1 p2 p3 p3-install p3-setup p3-sync p3-v1 p3-v2 \
	lab lab-ssh \
	bonus bonus-install bonus-setup check \
	clean clean-p1 clean-p2 clean-p3 clean-bonus clean-lab fclean

all: help

help:
	@printf '%s\n' \
		'Inception-of-Things (login elel-yak)' \
		'' \
		'make lab           - headless lab VM (sudo). SSH in, then run p1/p2/p3/bonus' \
		'make lab-ssh       - shell inside the lab VM' \
		'make p1            - cd p1 && vagrant up   (elel-yakS + elel-yakSW)' \
		'make p2            - cd p2 && vagrant up   (elel-yakS, three apps)' \
		'make p3-install    - docker, k3d, kubectl, helm, argocd CLI' \
		'make p3            - k3d cluster + Argo CD + wil42/playground' \
		'make p3-sync       - copy p3/confs/gitops to github.com/pix3l-p33p3r/elel-yak-iot and push' \
		'make p3-v1 / p3-v2 - flip the image tag in gitops and push (Argo syncs)' \
		'make bonus-install - latest GitLab CE (official image) in namespace gitlab' \
		'make bonus         - public GitLab project + point Argo at it' \
		'make check         - static checks (YAML / Vagrantfile / layout)' \
		'make clean         - destroy host p1/p2 VMs and the host k3d/gitlab, if any' \
		'make fclean        - clean plus the lab VM (everything)'

lab:
	cd bonus && ../scripts/vg up

lab-ssh:
	cd bonus && ../scripts/vg ssh

p1:
	cd p1 && ../scripts/vg up

p2:
	cd p2 && ../scripts/vg up

p3-install:
	./p3/scripts/install.sh

p3: p3-install
	./p3/scripts/setup.sh

p3-setup:
	./p3/scripts/setup.sh

p3-sync:
	./p3/scripts/push-gitops.sh

p3-v1:
	./p3/scripts/switch-version.sh v1

p3-v2:
	./p3/scripts/switch-version.sh v2

bonus-install:
	./bonus/scripts/install.sh

bonus: bonus-install
	./bonus/scripts/setup.sh

bonus-setup:
	./bonus/scripts/setup.sh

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
