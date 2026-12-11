#!/usr/bin/env bash
set -euo pipefail

# Create a public GitLab project with the same manifests as p3, then point Argo at it.

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
BONUS="${ROOT}/bonus"
# shellcheck source=/dev/null
source "${BONUS}/confs/gitlab.env"

echo "waiting for GitLab (first boot is slow, up to ~15 min)"
kubectl -n "${GITLAB_NS}" wait --for=condition=Available "deploy/${GITLAB_DEPLOY}" --timeout=1200s

ROOT_PASS="$(kubectl -n "${GITLAB_NS}" exec "deploy/${GITLAB_DEPLOY}" -- \
  cat /etc/gitlab/initial_root_password | awk '/^Password:/ { print $2 }')"

echo "creating a short-lived GitLab token (not committed)"
TOKEN="$(kubectl -n "${GITLAB_NS}" exec "deploy/${GITLAB_DEPLOY}" -- \
  gitlab-rails runner "user = User.find_by_username('root'); token = user.personal_access_tokens.create!(name: 'iot-lab', scopes: [:api, :write_repository], expires_at: 7.days.from_now); puts token.token")"
TOKEN="$(printf '%s\n' "${TOKEN}" | tail -n 1)"

PF_PID=""
cleanup() {
  if [ -n "${PF_PID}" ]; then
    kill "${PF_PID}" >/dev/null 2>&1 || true
  fi
}
trap cleanup EXIT

kubectl -n "${GITLAB_NS}" port-forward "svc/${GITLAB_SVC}" 8081:80 >/tmp/gitlab-port-forward.log 2>&1 &
PF_PID=$!
sleep 3

API="http://127.0.0.1:8081/api/v4"
if ! curl -fsS --header "PRIVATE-TOKEN: ${TOKEN}" "${API}/projects?search=${PROJECT}" \
  | grep -q "\"path\":\"${PROJECT}\""; then
  curl -fsS --request POST \
    --header "PRIVATE-TOKEN: ${TOKEN}" \
    --data "name=${PROJECT}&visibility=public" \
    "${API}/projects" >/dev/null
fi

WORKDIR="${ROOT}/.tmp/gitlab-${PROJECT}"
rm -rf "${WORKDIR}"
mkdir -p "${WORKDIR}"
cp -a "${ROOT}/p3/confs/gitops/." "${WORKDIR}/"
git -C "${WORKDIR}" init -b main
git -C "${WORKDIR}" add -A
git -C "${WORKDIR}" -c user.email="elel-yak@student.1337.ma" -c user.name="elel-yak" \
  commit -m "playground manifests"
git -C "${WORKDIR}" remote add origin "http://oauth2:${TOKEN}@127.0.0.1:8081/root/${PROJECT}.git"
git -C "${WORKDIR}" push -u origin main --force

kubectl apply -f "${BONUS}/confs/application.yaml"

echo
echo "GitLab root user: root"
echo "GitLab root password:"
printf '%s\n' "${ROOT_PASS}"
echo
echo "Argo CD now tracks the in-cluster GitLab project (public)."
echo "UI: kubectl -n ${GITLAB_NS} port-forward svc/${GITLAB_SVC} 8081:80"
echo "Then open http://127.0.0.1:8081  ."
echo "v1 <-> v2: edit the copy in GitLab (or p3/confs/gitops + re-run this push)."
echo "curl http://localhost:8888/"
