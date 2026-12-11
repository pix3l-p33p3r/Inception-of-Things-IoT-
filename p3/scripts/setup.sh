#!/usr/bin/env bash
set -euo pipefail

# Create the k3d cluster, namespaces, Argo CD, and the GitOps Application.

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
P3="${ROOT}/p3"
# shellcheck source=/dev/null
source "${P3}/confs/cluster.env"

if ! command -v k3d >/dev/null 2>&1 || ! command -v kubectl >/dev/null 2>&1; then
  echo "error: run ${P3}/scripts/install.sh first" >&2
  exit 1
fi

if k3d cluster list 2>/dev/null | awk 'NR > 1 { print $1 }' | grep -qx "${CLUSTER_NAME}"; then
  echo "k3d cluster ${CLUSTER_NAME} already exists"
else
  if ! k3d cluster create --config "${P3}/confs/k3d.yaml"; then
    echo "config file rejected, creating with CLI flags"
    k3d cluster create "${CLUSTER_NAME}" \
      --port "${HOST_PORT}:${HOST_PORT}@loadbalancer" \
      --wait
  fi
fi

k3d kubeconfig merge "${CLUSTER_NAME}" --kubeconfig-switch-context >/dev/null
kubectl cluster-info

kubectl create namespace "${ARGOCD_NS}" --dry-run=client -o yaml | kubectl apply -f -
kubectl create namespace "${DEV_NS}" --dry-run=client -o yaml | kubectl apply -f -

if ! kubectl -n "${ARGOCD_NS}" get deploy argocd-server >/dev/null 2>&1; then
  # --server-side: the applicationsets CRD is too big for client-side apply annotations.
  kubectl apply --server-side --force-conflicts -n "${ARGOCD_NS}" -f https://raw.githubusercontent.com/argoproj/argo-cd/stable/manifests/install.yaml
fi

echo "waiting for Argo CD"
kubectl -n "${ARGOCD_NS}" wait --for=condition=Available deploy/argocd-server --timeout=300s
kubectl -n "${ARGOCD_NS}" wait --for=condition=Available deploy/argocd-repo-server --timeout=300s
kubectl -n "${ARGOCD_NS}" wait --for=condition=Available deploy/argocd-applicationset-controller --timeout=300s || true

kubectl apply -f "${P3}/confs/application.yaml"

echo "waiting for the playground in ${DEV_NS}"
for _ in $(seq 1 90); do
  if kubectl -n "${DEV_NS}" get deploy elel-yak-playground >/dev/null 2>&1; then
    kubectl -n "${DEV_NS}" wait --for=condition=Available deploy/elel-yak-playground --timeout=180s
    break
  fi
  sleep 2
done

kubectl get ns
kubectl get pods -n "${DEV_NS}"
kubectl get application -n "${ARGOCD_NS}"

echo
echo "Argo CD admin password:"
kubectl -n "${ARGOCD_NS}" get secret argocd-initial-admin-secret \
  -o jsonpath='{.data.password}' | base64 -d
echo
echo
echo "UI (leave this running in another terminal):"
echo "  kubectl -n ${ARGOCD_NS} port-forward svc/argocd-server 8080:443"
echo "curl the app:"
echo "  curl http://localhost:${HOST_PORT}/"
