#!/usr/bin/env bash
set -euo pipefail

# K3s controller on elel-yakS. K3s also installs kubectl.

SERVER_IP="$1"
CLUSTER_TOKEN="$2"

# 1 GB of RAM is tight for Kubernetes: add swap and stop unused daemons.
if [ ! -f /swapfile ]; then
  fallocate -l 1G /swapfile
  chmod 600 /swapfile
  mkswap /swapfile >/dev/null
  swapon /swapfile
  echo '/swapfile none swap sw 0 0' >>/etc/fstab
fi
for unit in snapd.socket snapd unattended-upgrades multipathd.socket multipathd ModemManager udisks2 fwupd; do
  systemctl disable --now "${unit}" >/dev/null 2>&1 || true
done

export DEBIAN_FRONTEND=noninteractive
apt-get -o DPkg::Lock::Timeout=300 update
apt-get -o DPkg::Lock::Timeout=300 install -y curl net-tools

# Name of the interface that holds the private IP (enp0s8, eth1, ...).
IFACE="$(ip -o -4 addr show to "${SERVER_IP}" | awk '{ print $2 }')"
if [ -z "${IFACE}" ]; then
  echo "error: no interface has ${SERVER_IP}" >&2
  exit 1
fi

install -D -m 0644 /tmp/k3s.yaml /etc/rancher/k3s/config.yaml
curl -sfL https://get.k3s.io | K3S_TOKEN="${CLUSTER_TOKEN}" sh -s - server --flannel-iface "${IFACE}"

# Kubernetes node names are the hostname in lower case.
NODE="$(hostname | tr '[:upper:]' '[:lower:]')"
timeout 180 sh -c "until kubectl get node '${NODE}' >/dev/null 2>&1; do sleep 2; done"
kubectl wait --for=condition=Ready "node/${NODE}" --timeout=180s
kubectl get nodes -o wide
