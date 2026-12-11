#!/usr/bin/env bash
set -euo pipefail

# Runs as root inside the lab VM on first boot.
# Installs what part 1 and part 2 need (Vagrant + VirtualBox, nested)
# and what part 3 needs (Docker, k3d, kubectl, helm, argocd).

export DEBIAN_FRONTEND=noninteractive
apt-get update -y
apt-get install -y \
  virtualbox \
  linux-headers-generic \
  vagrant \
  make \
  jq \
  curl \
  ca-certificates \
  tar

install_release() {
  local repo="$1" asset="$2" bin="$3"
  local tag url tmp
  tag="$(curl -fsSL -o /dev/null -w '%{url_effective}' "https://github.com/${repo}/releases/latest")"
  tag="${tag##*/}"
  tag="${tag#v}"
  url="https://github.com/${repo}/releases/download/v${tag}/${asset//VERSION/${tag}}"
  tmp="$(mktemp -d)"
  curl -fsSL -o "${tmp}/asset" "${url}"
  tar -C "${tmp}" -xzf "${tmp}/asset"
  found="$(find "${tmp}" -type f -name "${bin}" -print -quit)"
  install -m 0755 "${found}" "/usr/local/bin/${bin}"
  rm -rf "${tmp}"
}

install_release jesseduffield/lazygit "lazygit_VERSION_Linux_x86_64.tar.gz" lazygit
install_release jesseduffield/lazydocker "lazydocker_VERSION_Linux_x86_64.tar.gz" lazydocker
install_release derailed/k9s "k9s_Linux_amd64.tar.gz" k9s
install_release TNK-Studio/lazykube "lazykube_linux_amd64.tar.gz" lazykube

usermod -aG vboxusers vagrant || true
modprobe vboxdrv || true

if [ -x /iot/p3/scripts/install.sh ]; then
  bash /iot/p3/scripts/install.sh
fi

echo
echo "Lab VM is ready. From inside this VM:"
echo "  cd /iot/p1 && vagrant up"
echo "  cd /iot/p2 && vagrant up     # only after: cd /iot/p1 && vagrant destroy -f"
echo "  cd /iot && ./p3/scripts/setup.sh"
echo "  cd /iot && ./bonus/scripts/install.sh && ./bonus/scripts/setup.sh"
echo "Monitors: k9s and lazykube (cluster), lazydocker (containers), lazygit (git), jq"
