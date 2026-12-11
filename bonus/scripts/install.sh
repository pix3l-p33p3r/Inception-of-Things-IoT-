#!/usr/bin/env bash
set -euo pipefail

# Latest GitLab CE (official image) into namespace gitlab.
# Requires the p3 k3d cluster (and a lot of RAM).

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
BONUS="${ROOT}/bonus"
# shellcheck source=/dev/null
source "${BONUS}/confs/gitlab.env"

if ! command -v kubectl >/dev/null 2>&1; then
  echo "error: kubectl is missing; run ${ROOT}/p3/scripts/install.sh" >&2
  exit 1
fi

echo "WARNING: GitLab is RAM-heavy. Plan for about 6 GB RAM / 3 CPU."
echo "The p1/p2 boxes (1 CPU, 1 GB) cannot run this. Use a host with spare RAM"
echo "or the bonus Vagrantfile (8 GB / 4 CPU)."

kubectl apply -f "${BONUS}/confs/gitlab.yaml"

echo "GitLab manifests applied in namespace ${GITLAB_NS}. First boot takes several minutes."
echo "Watch with: kubectl -n ${GITLAB_NS} get pods -w"
echo "Then run: ${BONUS}/scripts/setup.sh"
