#!/usr/bin/env bash
set -euo pipefail

# One-command copy + commit + push of p3/confs/gitops/ to the public GitOps repo.
# Argo CD then syncs by itself (automated policy).

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
SRC="${ROOT}/p3/confs/gitops"
REPO_URL="${GITOPS_REPO_URL:-https://github.com/pix3l-p33p3r/elel-yak-iot.git}"
WORKDIR="${GITOPS_DIR:-${ROOT}/.tmp/elel-yak-iot}"
MSG="${1:-sync gitops from Inception-of-Things}"

if [ ! -f "${SRC}/deployment.yaml" ]; then
  echo "error: missing ${SRC}/deployment.yaml" >&2
  exit 1
fi

mkdir -p "$(dirname "${WORKDIR}")"
if [ -d "${WORKDIR}/.git" ]; then
  git -C "${WORKDIR}" fetch origin
else
  rm -rf "${WORKDIR}"
  git clone "${REPO_URL}" "${WORKDIR}"
fi
DEFAULT_BRANCH="$(git -C "${WORKDIR}" symbolic-ref --short refs/remotes/origin/HEAD 2>/dev/null | sed 's|^origin/||')"
DEFAULT_BRANCH="${DEFAULT_BRANCH:-master}"
git -C "${WORKDIR}" checkout "${DEFAULT_BRANCH}"
git -C "${WORKDIR}" pull --ff-only origin "${DEFAULT_BRANCH}"

cp -a "${SRC}/." "${WORKDIR}/"
git -C "${WORKDIR}" add -A
if git -C "${WORKDIR}" diff --cached --quiet; then
  echo "gitops repo already matches ${SRC}"
  exit 0
fi
git -C "${WORKDIR}" commit -m "${MSG}"
git -C "${WORKDIR}" push origin HEAD
echo "pushed to ${REPO_URL}"
echo "Argo CD will sync. Then: curl http://localhost:8888/"
