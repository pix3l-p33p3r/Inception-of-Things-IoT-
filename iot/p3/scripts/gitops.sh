#!/usr/bin/env bash
set -euo pipefail

# Work on the public GitOps repository that Argo CD watches.
#   gitops.sh sync   publish p3/confs/gitops/ (first push, or reset to it)
#   gitops.sh v1|v2  change only the image tag in that repository
# GITOPS_REPO_URL overrides the repository (used for the GitLab one).

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
export PATH="${IOT_BIN:-${IOT_HOME:-${HOME}/.iot}/bin}:${PATH}"
ACTION="${1:-}"
case "${ACTION}" in
  sync | v1 | v2) ;;
  *)
    echo "usage: $0 sync|v1|v2" >&2
    exit 1
    ;;
esac

URL="${GITOPS_REPO_URL:-}"
if [ -z "${URL}" ]; then
  [ -s "${ROOT}/.tmp/gitops-url" ] || "${ROOT}/p3/scripts/repo.sh"
  URL="$(cat "${ROOT}/.tmp/gitops-url")"
fi

# Push to GitHub with the SSH key, or with the "gh" login when there is no key.
PUSH_URL="${URL}"
GIT=(git)
case "${URL}" in
  https://github.com/*)
    if { ssh -o BatchMode=yes -T git@github.com 2>&1 || true; } | grep -q '^Hi '; then
      PUSH_URL="git@github.com:${URL#https://github.com/}"
    else
      GIT=(git -c credential.helper= -c 'credential.helper=!gh auth git-credential')
    fi
    ;;
esac
# A fresh machine may have no git identity yet.
if [ -z "$(git config user.email || true)" ]; then
  GIT+=(-c user.name=iot-lab -c user.email=iot-lab@localhost)
fi

WORKDIR="${ROOT}/.tmp/gitops"
rm -rf "${WORKDIR}"
mkdir -p "${ROOT}/.tmp"
"${GIT[@]}" clone --quiet "${PUSH_URL}" "${WORKDIR}"
# A brand new repository has no branch yet.
if ! git -C "${WORKDIR}" rev-parse --verify --quiet HEAD >/dev/null; then
  git -C "${WORKDIR}" symbolic-ref HEAD refs/heads/main
fi

if [ "${ACTION}" = "sync" ] || [ ! -f "${WORKDIR}/deployment.yaml" ]; then
  cp "${ROOT}/p3/confs/gitops/deployment.yaml" "${ROOT}/p3/confs/gitops/README.md" "${WORKDIR}/"
fi
if [ "${ACTION}" != "sync" ]; then
  sed -i "s|\(wil42/playground\):v[12]|\1:${ACTION}|" "${WORKDIR}/deployment.yaml"
fi
grep 'image:' "${WORKDIR}/deployment.yaml"

git -C "${WORKDIR}" add -A
if git -C "${WORKDIR}" diff --cached --quiet; then
  echo "repository is already up to date"
else
  "${GIT[@]}" -C "${WORKDIR}" commit --quiet -m "playground ${ACTION}"
  "${GIT[@]}" -C "${WORKDIR}" push --quiet origin HEAD
  echo "pushed"
fi

# Ask Argo CD to look now instead of waiting for its 3 minute poll.
if command -v kubectl >/dev/null 2>&1; then
  kubectl -n argocd annotate application elel-yak-playground \
    argocd.argoproj.io/refresh=normal --overwrite >/dev/null 2>&1 || true
fi
echo "check with: curl http://localhost:8888/"
