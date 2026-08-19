#!/usr/bin/env bash
set -euo pipefail

# Flip wil42/playground between v1 and v2 in the GitOps manifests and push.
# Usage: switch-version.sh v2
#        switch-version.sh v1

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
TARGET="${1:-}"
FILE="${ROOT}/p3/confs/gitops/deployment.yaml"

if [ "${TARGET}" != "v1" ] && [ "${TARGET}" != "v2" ]; then
  echo "usage: $0 v1|v2" >&2
  exit 1
fi

if grep -q "wil42/playground:${TARGET}" "${FILE}"; then
  echo "already on ${TARGET}"
else
  sed -i "s|wil42/playground:v[12]|wil42/playground:${TARGET}|g" "${FILE}"
fi

grep -E "image: wil42/playground" "${FILE}"
"${ROOT}/p3/scripts/push-gitops.sh" "playground ${TARGET}"
echo "wait for Argo, then: curl http://localhost:8888/"
