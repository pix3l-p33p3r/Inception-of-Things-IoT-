#!/usr/bin/env bash
set -euo pipefail

# Create the k3d cluster, the namespaces, Argo CD and the GitOps Application.
# GITOPS_REPO_URL skips GitHub and points Argo CD at another repository.

export PATH="${IOT_BIN:-${IOT_HOME:-${HOME}/.iot}/bin}:${PATH}"
SELF="$(cd "$(dirname "$0")" && pwd)/$(basename "$0")"
P3="$(dirname "$(dirname "${SELF}")")"
# shellcheck source=/dev/null
source "${P3}/confs/cluster.env"

for tool in docker kubectl k3d git curl; do
  if ! command -v "${tool}" >/dev/null 2>&1; then
    echo "error: ${tool} is missing; run ${P3}/scripts/install.sh" >&2
    exit 1
  fi
done

# Right after install.sh the shell does not have the docker group yet.
if ! docker info >/dev/null 2>&1; then
  if [ -z "${IOT_SG:-}" ] && getent group docker | grep -qw "$(id -un)"; then
    exec env IOT_SG=1 sg docker -c "$(printf '%q' "${SELF}")"
  fi
  echo "error: cannot talk to Docker (is it running? are you in the docker group?)" >&2
  exit 1
fi

# Rootless Docker without the "cpu" cgroup cannot run K3s: k3d would hang.
if docker info --format '{{join .SecurityOptions " "}}' | grep -q rootless; then
  controllers="/sys/fs/cgroup/user.slice/user-$(id -u).slice/user@$(id -u).service/cgroup.controllers"
  if ! grep -qw cpu "${controllers}" 2>/dev/null; then
    echo "error: this Docker is rootless without the cpu cgroup; K3d cannot run here." >&2
    echo "Run part 3 inside your virtual machine, with Docker running as root." >&2
    exit 1
  fi
fi

# The public repository Argo CD reads. repo.sh creates it when missing.
if [ -z "${GITOPS_REPO_URL:-}" ]; then
  "${P3}/scripts/repo.sh"
  REPO_URL="$(cat "${P3}/../.tmp/gitops-url")"
  # Fills an empty repository, and puts a reused one back on version 1.
  "${P3}/scripts/gitops.sh" v1
else
  REPO_URL="${GITOPS_REPO_URL}"
fi

if ! k3d cluster list "${CLUSTER_NAME}" >/dev/null 2>&1; then
  k3d cluster create --config "${P3}/confs/k3d.yaml" --timeout 300s
fi
k3d cluster start "${CLUSTER_NAME}"
k3d kubeconfig merge "${CLUSTER_NAME}" --kubeconfig-merge-default --kubeconfig-switch-context >/dev/null
# A new API server refuses requests for a few seconds.
timeout 180 sh -c 'until kubectl get --raw /readyz >/dev/null 2>&1 && kubectl get nodes -o name | grep -q .; do sleep 2; done'
kubectl wait --for=condition=Ready nodes --all --timeout=180s

for ns in "${ARGOCD_NS}" "${DEV_NS}"; do
  kubectl create namespace "${ns}" --dry-run=client -o yaml | kubectl apply -f -
done

# --server-side: the ApplicationSet CRD is too big for a client-side apply.
kubectl apply -n "${ARGOCD_NS}" --server-side --force-conflicts \
  -f https://raw.githubusercontent.com/argoproj/argo-cd/stable/manifests/install.yaml

echo "waiting for Argo CD"
kubectl -n "${ARGOCD_NS}" wait --for=condition=Available deploy --all --timeout=600s
kubectl -n "${ARGOCD_NS}" rollout status statefulset/argocd-application-controller --timeout=600s

sed "s|__GITOPS_REPO_URL__|${REPO_URL}|" "${P3}/confs/application.yaml" | kubectl apply -f -

echo "waiting for the application in ${DEV_NS}"
if ! timeout 300 sh -c "until curl -fsS http://localhost:${HOST_PORT}/ >/dev/null 2>&1; do sleep 5; done"; then
  echo "error: no answer on port ${HOST_PORT}" >&2
  kubectl -n "${ARGOCD_NS}" get application -o yaml >&2
  exit 1
fi

kubectl get ns
kubectl get pods -n "${DEV_NS}"
kubectl get application -n "${ARGOCD_NS}"
curl -fsS "http://localhost:${HOST_PORT}/"
echo
echo "Argo CD UI and password: make ui"
