#!/usr/bin/env bash
set -euo pipefail

# Latest official GitLab chart into namespace gitlab.
# Requires the p3 k3d cluster (and a lot of RAM).

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
BONUS="${ROOT}/bonus"
# shellcheck source=/dev/null
source "${BONUS}/confs/gitlab.env"

if ! command -v helm >/dev/null 2>&1; then
  echo "error: helm is missing; run ${ROOT}/p3/scripts/install.sh" >&2
  exit 1
fi
if ! command -v kubectl >/dev/null 2>&1; then
  echo "error: kubectl is missing; run ${ROOT}/p3/scripts/install.sh" >&2
  exit 1
fi

echo "WARNING: GitLab is RAM-heavy. Official minimum is about 6 GB RAM / 3 CPU."
echo "The p1/p2 boxes (1 CPU, 1 GB) cannot run this. Use a host with spare RAM"
echo "or the bonus Vagrantfile (8 GB / 4 CPU)."

helm repo add gitlab https://charts.gitlab.io/ >/dev/null
helm repo update gitlab

kubectl create namespace "${GITLAB_NS}" --dry-run=client -o yaml | kubectl apply -f -

helm upgrade --install "${HELM_RELEASE}" gitlab/gitlab \
  --namespace "${GITLAB_NS}" \
  --values "${BONUS}/confs/gitlab-values.yaml" \
  --timeout 20m \
  --wait=false

echo "GitLab chart accepted. Pods will take several minutes."
echo "Watch with: kubectl -n ${GITLAB_NS} get pods -w"
echo "Then run: ${BONUS}/scripts/setup.sh"
