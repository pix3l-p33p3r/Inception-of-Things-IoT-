#!/usr/bin/env bash
set -euo pipefail

# K3s agent on elel-yakSW. Joins the controller with the shared cluster token.

SERVER_IP="${1:-192.168.56.110}"
WORKER_IP="${2:-192.168.56.111}"
CLUSTER_TOKEN="${3:-}"
CONF_DIR="/vagrant/confs"

export DEBIAN_FRONTEND=noninteractive
apt-get update -y
apt-get install -y curl ca-certificates

# 1 GB VM: the Ubuntu cloud image ships snapd, multipathd and unattended-upgrades,
# which eat RAM that K3s needs. Disable them and add a swap file.
systemctl disable --now snapd.service snapd.socket snapd.seeded.service \
  multipathd.service multipathd.socket unattended-upgrades.service \
  apt-daily.timer apt-daily-upgrade.timer >/dev/null 2>&1 || true
if [ ! -f /swapfile ]; then
  fallocate -l 1G /swapfile
  chmod 600 /swapfile
  mkswap /swapfile >/dev/null
  swapon /swapfile
  echo "/swapfile none swap sw 0 0" >> /etc/fstab
fi

iface_for_ip() {
  local ip="$1"
  ip -o -4 addr show | awk -v needle="${ip}/" '$4 ~ needle { print $2; exit }'
}

IFACE="$(iface_for_ip "${WORKER_IP}")"
if [ -z "${IFACE}" ]; then
  echo "error: no interface has ${WORKER_IP}" >&2
  ip -o -4 addr show >&2
  exit 1
fi

install_kubectl() {
  if command -v kubectl >/dev/null 2>&1; then
    return 0
  fi
  local ver
  ver="$(curl -fsSL https://dl.k8s.io/release/stable.txt)"
  curl -fsSLo /usr/local/bin/kubectl "https://dl.k8s.io/release/${ver}/bin/linux/amd64/kubectl"
  chmod +x /usr/local/bin/kubectl
}

TOKEN="${CLUSTER_TOKEN}"
if [ -z "${TOKEN}" ] && [ -f "${CONF_DIR}/cluster-token" ]; then
  TOKEN="$(cat "${CONF_DIR}/cluster-token")"
fi
if [ -z "${TOKEN}" ]; then
  echo "waiting for ${CONF_DIR}/node-token from the server"
  for _ in $(seq 1 90); do
    if [ -s "${CONF_DIR}/node-token" ]; then
      TOKEN="$(cat "${CONF_DIR}/node-token")"
      break
    fi
    sleep 2
  done
fi
if [ -z "${TOKEN}" ]; then
  echo "error: no cluster token available for the agent" >&2
  exit 1
fi

if [ ! -f /etc/systemd/system/k3s-agent.service ]; then
  curl -sfL https://get.k3s.io | \
    K3S_URL="https://${SERVER_IP}:6443" \
    K3S_TOKEN="${TOKEN}" \
    sh -s - agent \
      --node-ip "${WORKER_IP}" \
      --flannel-iface "${IFACE}"
fi

install_kubectl

if [ -f "${CONF_DIR}/k3s.yaml" ]; then
  install -d -m 0755 /home/vagrant/.kube /root/.kube
  cp "${CONF_DIR}/k3s.yaml" /home/vagrant/.kube/config
  cp "${CONF_DIR}/k3s.yaml" /root/.kube/config
  chown -R vagrant:vagrant /home/vagrant/.kube
fi

export KUBECONFIG="${HOME}/.kube/config"
if [ -f /root/.kube/config ]; then
  export KUBECONFIG=/root/.kube/config
fi
if [ -n "${KUBECONFIG:-}" ] && [ -f "${KUBECONFIG}" ]; then
  kubectl get nodes -o wide || true
fi
