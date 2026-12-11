#!/usr/bin/env bash
set -euo pipefail

# K3s controller (server) on elel-yakS.

SERVER_IP="${1:-192.168.56.110}"
CLUSTER_TOKEN="${2:-}"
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

IFACE="$(iface_for_ip "${SERVER_IP}")"
if [ -z "${IFACE}" ]; then
  echo "error: no interface has ${SERVER_IP}" >&2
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

if [ ! -f /etc/rancher/k3s/k3s.yaml ]; then
  if [ -z "${CLUSTER_TOKEN}" ]; then
    echo "error: cluster token was not passed by the Vagrantfile" >&2
    exit 1
  fi
  curl -sfL https://get.k3s.io | K3S_TOKEN="${CLUSTER_TOKEN}" sh -s - server \
    --write-kubeconfig-mode 644 \
    --disable metrics-server \
    --disable local-storage \
    --node-ip "${SERVER_IP}" \
    --advertise-address "${SERVER_IP}" \
    --tls-san "${SERVER_IP}" \
    --tls-san "elel-yakS" \
    --flannel-iface "${IFACE}"
fi

install_kubectl

for _ in $(seq 1 90); do
  if [ -f /var/lib/rancher/k3s/server/node-token ]; then
    break
  fi
  sleep 2
done
if [ ! -f /var/lib/rancher/k3s/server/node-token ]; then
  echo "error: k3s node-token never appeared" >&2
  exit 1
fi

install -d -m 0755 "${CONF_DIR}"
cp /var/lib/rancher/k3s/server/node-token "${CONF_DIR}/node-token"
chmod 644 "${CONF_DIR}/node-token"
sed "s/127.0.0.1/${SERVER_IP}/g; s/localhost/${SERVER_IP}/g" \
  /etc/rancher/k3s/k3s.yaml > "${CONF_DIR}/k3s.yaml"
chmod 644 "${CONF_DIR}/k3s.yaml"

install -d -m 0755 /home/vagrant/.kube /root/.kube
cp "${CONF_DIR}/k3s.yaml" /home/vagrant/.kube/config
cp /etc/rancher/k3s/k3s.yaml /root/.kube/config
chown -R vagrant:vagrant /home/vagrant/.kube

export KUBECONFIG=/etc/rancher/k3s/k3s.yaml
# Kubernetes lowercases node names (hostname elel-yakS -> node elel-yaks), and
# kubectl wait fails at once if no node object exists yet, so poll first.
for _ in $(seq 1 60); do
  [ -n "$(kubectl get nodes -o name 2>/dev/null)" ] && break
  sleep 3
done
kubectl wait --for=condition=Ready nodes --all --timeout=180s
kubectl get nodes -o wide
