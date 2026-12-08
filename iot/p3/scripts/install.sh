#!/usr/bin/env bash
set -euo pipefail

# Install Docker, kubectl and k3d. Does nothing for tools already present.
# IOT_BIN chooses where kubectl and k3d go (default /usr/local/bin).

SUDO=""
if [ "$(id -u)" -ne 0 ]; then
  SUDO="sudo"
fi
BIN="${IOT_BIN:-/usr/local/bin}"
BIN_SUDO=""
if [ ! -w "${BIN}" ]; then
  BIN_SUDO="${SUDO}"
fi

need() { ! command -v "$1" >/dev/null 2>&1; }

fetch() { # url name
  ${BIN_SUDO} curl -fsSL -o "${BIN}/$2" "$1"
  ${BIN_SUDO} chmod +x "${BIN}/$2"
}

if need curl || need git; then
  ${SUDO} apt-get update
  ${SUDO} apt-get install -y ca-certificates curl git
fi

if need docker; then
  curl -fsSL https://get.docker.com | ${SUDO} sh
  ${SUDO} systemctl enable --now docker
  # Lets the user run docker without sudo (setup.sh picks up the new group).
  ${SUDO} usermod -aG docker "${SUDO_USER:-$(id -un)}"
fi

if need kubectl; then
  ver="$(curl -fsSL https://dl.k8s.io/release/stable.txt)"
  fetch "https://dl.k8s.io/release/${ver}/bin/linux/amd64/kubectl" kubectl
fi

if need k3d; then
  fetch https://github.com/k3d-io/k3d/releases/latest/download/k3d-linux-amd64 k3d
fi

docker --version
echo "kubectl and k3d are installed"
