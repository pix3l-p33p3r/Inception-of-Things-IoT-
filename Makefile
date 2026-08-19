# Inception-of-Things — document the commands, do not hide them.

.POSIX:
.PHONY: help all p1 p2 p3 p3-install p3-setup p3-sync p3-v1 p3-v2 \
	bonus bonus-install bonus-setup check \
	clean clean-p1 clean-p2 clean-p3 clean-bonus

all: help

help:
	@printf '%s\n' \
		'Inception-of-Things (login elel-yak)' \
		'' \
		'make p1            - cd p1 && vagrant up   (elel-yakS + elel-yakSW)' \
		'make p2            - cd p2 && vagrant up   (elel-yakS, three apps)' \
		'make p3-install    - docker, k3d, kubectl, helm, argocd CLI' \
		'make p3            - k3d cluster + Argo CD + wil42/playground' \
		'make p3-sync       - copy p3/confs/gitops to github.com/pix3l-p33p3r/elel-yak-iot and push' \
		'make p3-v1 / p3-v2 - flip the image tag in gitops and push (Argo syncs)' \
		'make bonus-install - helm install official GitLab in namespace gitlab' \
		'make bonus         - public GitLab project + point Argo at it' \
		'make check         - static checks (YAML / Vagrantfile / layout)' \
		'make clean-p1|p2|p3|bonus'

p1:
	cd p1 && vagrant up

p2:
	cd p2 && vagrant up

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
	cd p1 && vagrant destroy -f

clean-p2:
	cd p2 && vagrant destroy -f

clean-p3:
	k3d cluster delete iot || true

clean-bonus:
	helm uninstall gitlab -n gitlab || true
	kubectl delete namespace gitlab --ignore-not-found

clean: clean-p1 clean-p2 clean-p3 clean-bonus
