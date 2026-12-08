#!/usr/bin/env bash
set -euo pipefail

# Make sure the public GitOps repository exists, and remember its URL in
# .tmp/gitops-url. It belongs to the GitHub account of whoever runs this.
#   REPO=elel-yak-iot_01   use another repository name (tests)
#   GITHUB_OWNER=someone   use another account or organisation
#
# A name that already exists is handled like this:
#   empty or already holding the playground  -> reused
#   private, or holding something else       -> left untouched, NAME_01 ... NAME_09
#                                               is tried (error if REPO was given)

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
# shellcheck source=/dev/null
source "${ROOT}/p3/confs/cluster.env"
URL_FILE="${ROOT}/.tmp/gitops-url"
export PATH="${IOT_BIN:-${IOT_HOME:-${HOME}/.iot}/bin}:${PATH}"

GITHUB_URL="${GITHUB_URL:-https://github.com}"

anon_git() { GIT_CONFIG_GLOBAL=/dev/null GIT_TERMINAL_PROMPT=0 git "$@"; }
# True when anyone can read the repository, without any credential.
is_public() { anon_git ls-remote "$1" >/dev/null 2>&1; }

# Content of a public repository: empty, ours or other.
content_of() {
  local tmp result=other
  tmp="$(mktemp -d)"
  anon_git clone --quiet --depth 1 "$1" "${tmp}/repo" >/dev/null 2>&1
  if ! git -C "${tmp}/repo" rev-parse --verify --quiet HEAD >/dev/null; then
    result=empty
  elif grep -qs 'image: wil42/playground:' "${tmp}/repo/deployment.yaml"; then
    result=ours
  fi
  rm -rf "${tmp}"
  echo "${result}"
}

usable() { [ "$(content_of "$1")" != other ]; }

remember() {
  echo "$1" >"${URL_FILE}"
  echo "GitOps repository: $1"
  exit 0
}

mkdir -p "${ROOT}/.tmp"

if [ -z "${REPO:-}" ] && [ -z "${GITHUB_OWNER:-}" ] && [ -s "${URL_FILE}" ]; then
  saved="$(cat "${URL_FILE}")"
  if is_public "${saved}" && usable "${saved}"; then
    remember "${saved}"
  fi
fi

NAME="${REPO:-${REPO_NAME}}"
case "${NAME}" in
  *"${LOGIN}"*) ;;
  *) echo "warning: the subject wants a member login (${LOGIN}) in the repository name" >&2 ;;
esac

# "ssh -T" greets with the account name. It always exits with an error.
OWNER="${GITHUB_OWNER:-$({ ssh -o BatchMode=yes -o StrictHostKeyChecking=accept-new \
  -T git@github.com 2>&1 || true; } | sed -n 's|^Hi \([^!/]*\)!.*|\1|p')}"

install_gh() {
  command -v gh >/dev/null 2>&1 && return 0
  local bin="${IOT_BIN:-${IOT_HOME:-${HOME}/.iot}/bin}" tag tmp
  tag="$(curl -fsS -o /dev/null -w '%{redirect_url}' https://github.com/cli/cli/releases/latest)"
  tag="${tag##*/v}"
  tmp="$(mktemp -d)"
  curl -fsSL "https://github.com/cli/cli/releases/download/v${tag}/gh_${tag}_linux_amd64.tar.gz" \
    | tar -xz -C "${tmp}"
  mkdir -p "${bin}"
  install -m 0755 "${tmp}/gh_${tag}_linux_amd64/bin/gh" "${bin}/gh"
  rm -rf "${tmp}"
}

gh_login() {
  install_gh
  if ! gh auth status >/dev/null 2>&1; then
    echo "GitHub login needed once: follow the browser steps below." >&2
    gh auth login --hostname github.com --web --git-protocol ssh --skip-ssh-key
  fi
}

if [ -z "${OWNER}" ]; then
  gh_login
  OWNER="$(gh api user --jq .login)"
fi
CANDIDATES=("${NAME}")
if [ -z "${REPO:-}" ]; then
  for i in 1 2 3 4 5 6 7 8 9; do CANDIDATES+=("${NAME}_0${i}"); done
fi

for candidate in "${CANDIDATES[@]}"; do
  url="${GITHUB_URL}/${OWNER}/${candidate}"
  if is_public "${url}"; then
    usable "${url}" && remember "${url}"
    echo "${url} holds another project: leaving it untouched" >&2
    continue
  fi
  gh_login
  if gh repo view "${OWNER}/${candidate}" >/dev/null 2>&1; then
    echo "${OWNER}/${candidate} exists but is private: leaving it untouched" >&2
    continue
  fi
  echo "creating the public repository ${OWNER}/${candidate}"
  gh repo create "${OWNER}/${candidate}" --public \
    --description "Inception-of-Things GitOps repository (${LOGIN})"
  remember "${url}"
done

echo "error: cannot use ${OWNER}/${NAME}." >&2
echo "Choose another name: make REPO=${LOGIN}-iot_test" >&2
exit 1
