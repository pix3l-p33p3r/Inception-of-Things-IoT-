#!/usr/bin/env bash
set -euo pipefail

# Latest official GitLab chart into namespace gitlab.
# Requires the p3 k3d cluster and about 8 GB of free RAM.

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
BONUS="${ROOT}/bonus"
# shellcheck source=/dev/null
source "${BONUS}/confs/gitlab.env"

if ! command -v kubectl >/dev/null 2>&1 || ! kubectl cluster-info >/dev/null 2>&1; then
  echo "error: no cluster; run 'make p3' first" >&2
  exit 1
fi

if ! command -v helm >/dev/null 2>&1; then
  curl -fsSL https://raw.githubusercontent.com/helm/helm/main/scripts/get-helm-4 | bash
fi

kubectl create namespace "${GITLAB_NS}" --dry-run=client -o yaml | kubectl apply -f -

# PostgreSQL password: random, created once, never committed.
if ! kubectl -n "${GITLAB_NS}" get secret gitlab-postgresql >/dev/null 2>&1; then
  kubectl -n "${GITLAB_NS}" create secret generic gitlab-postgresql \
    --from-literal=password="$(head -c 24 /dev/urandom | od -An -tx1 | tr -d ' \n')"
fi

kubectl -n "${GITLAB_NS}" apply -f "${BONUS}/confs/dependencies.yaml"
kubectl -n "${GITLAB_NS}" rollout status deploy/postgresql --timeout=300s
kubectl -n "${GITLAB_NS}" rollout status deploy/redis --timeout=300s

helm repo add gitlab https://charts.gitlab.io/ --force-update >/dev/null
helm repo update gitlab

helm upgrade --install "${HELM_RELEASE}" gitlab/gitlab \
  --namespace "${GITLAB_NS}" \
  --values "${BONUS}/confs/gitlab-values.yaml" \
  --timeout 20m

echo "waiting for GitLab (10 to 20 minutes on a first install)"
kubectl -n "${GITLAB_NS}" rollout status "deploy/${HELM_RELEASE}-webservice-default" --timeout=1800s
kubectl -n "${GITLAB_NS}" rollout status "deploy/${HELM_RELEASE}-toolbox" --timeout=600s
kubectl -n "${GITLAB_NS}" get pods
