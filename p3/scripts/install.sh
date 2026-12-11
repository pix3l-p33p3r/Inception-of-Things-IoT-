#!/usr/bin/env bash
set -euo pipefail

# Install Docker, k3d, kubectl, helm, and the Argo CD CLI for the defense.

if [ "$(id -u)" -eq 0 ]; then
  SUDO=""
else
  SUDO="sudo"
fi

INVOKING_USER="${SUDO_USER:-${USER}}"

export DEBIAN_FRONTEND=noninteractive
${SUDO} apt-get update -y
${SUDO} apt-get install -y \
  ca-certificates \
  curl \
  git \
  make \
  gnupg \
  apt-transport-https \
  lsb-release

if ! command -v docker >/dev/null 2>&1; then
  curl -fsSL https://get.docker.com | ${SUDO} sh
fi
${SUDO} systemctl enable --now docker
if id "${INVOKING_USER}" >/dev/null 2>&1; then
  ${SUDO} usermod -aG docker "${INVOKING_USER}" || true
fi

if ! command -v kubectl >/dev/null 2>&1; then
  ver="$(curl -fsSL https://dl.k8s.io/release/stable.txt)"
  ${SUDO} curl -fsSLo /usr/local/bin/kubectl "https://dl.k8s.io/release/${ver}/bin/linux/amd64/kubectl"
  ${SUDO} chmod +x /usr/local/bin/kubectl
fi

if ! command -v k3d >/dev/null 2>&1; then
  curl -s https://raw.githubusercontent.com/k3d-io/k3d/main/install.sh | ${SUDO} bash
fi

if ! command -v helm >/dev/null 2>&1; then
  curl -fsSL https://raw.githubusercontent.com/helm/helm/main/scripts/get-helm-3 | ${SUDO} bash
fi

if ! command -v argocd >/dev/null 2>&1; then
  ${SUDO} curl -fsSLo /usr/local/bin/argocd \
    https://github.com/argoproj/argo-cd/releases/latest/download/argocd-linux-amd64
  ${SUDO} chmod +x /usr/local/bin/argocd
fi

echo "installed:"
docker --version
k3d version
kubectl version --client
helm version
argocd version --client
echo
echo "If docker just added your user to the docker group, log out and back in"
echo "(or run: newgrp docker) before 'make p3'."
