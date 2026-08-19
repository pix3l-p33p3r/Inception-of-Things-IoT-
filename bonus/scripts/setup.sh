#!/usr/bin/env bash
set -euo pipefail

# Create a public GitLab project with the same manifests as p3, then point Argo at it.

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
BONUS="${ROOT}/bonus"
# shellcheck source=/dev/null
source "${BONUS}/confs/gitlab.env"

WEB_SVC="${WEB_SVC:-gitlab-webservice-default}"
TOOLBOX="${TOOLBOX:-gitlab-toolbox}"

echo "waiting for GitLab webservice (this is slow)"
for _ in $(seq 1 180); do
  if kubectl -n "${GITLAB_NS}" get svc "${WEB_SVC}" >/dev/null 2>&1 \
    && kubectl -n "${GITLAB_NS}" get deploy "${TOOLBOX}" >/dev/null 2>&1; then
    if kubectl -n "${GITLAB_NS}" wait --for=condition=Available "deploy/${WEB_SVC}" --timeout=30s >/dev/null 2>&1 \
      && kubectl -n "${GITLAB_NS}" wait --for=condition=Available "deploy/${TOOLBOX}" --timeout=30s >/dev/null 2>&1; then
      break
    fi
  fi
  sleep 10
done

if ! kubectl -n "${GITLAB_NS}" get svc "${WEB_SVC}" >/dev/null 2>&1; then
  echo "error: ${WEB_SVC} is not in namespace ${GITLAB_NS}" >&2
  kubectl -n "${GITLAB_NS}" get pods,svc >&2
  exit 1
fi

kubectl -n "${GITLAB_NS}" wait --for=condition=Available "deploy/${WEB_SVC}" --timeout=600s
kubectl -n "${GITLAB_NS}" wait --for=condition=Available "deploy/${TOOLBOX}" --timeout=300s

ROOT_PASS="$(kubectl -n "${GITLAB_NS}" get secret gitlab-gitlab-initial-root-password \
  -o jsonpath='{.data.password}' | base64 -d)"

echo "creating a short-lived GitLab token (not committed)"
TOKEN="$(kubectl -n "${GITLAB_NS}" exec "deploy/${TOOLBOX}" -- \
  gitlab-rails runner "user = User.find_by_username('root'); token = user.personal_access_tokens.create!(name: 'iot-lab', scopes: [:api, :write_repository], expires_at: 7.days.from_now); puts token.token")"
TOKEN="$(printf '%s\n' "${TOKEN}" | tail -n 1)"

PF_PID=""
cleanup() {
  if [ -n "${PF_PID}" ]; then
    kill "${PF_PID}" >/dev/null 2>&1 || true
  fi
}
trap cleanup EXIT

kubectl -n "${GITLAB_NS}" port-forward "svc/${WEB_SVC}" 8081:8181 >/tmp/gitlab-port-forward.log 2>&1 &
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
echo "UI: kubectl -n ${GITLAB_NS} port-forward svc/${WEB_SVC} 8081:8181"
echo "Then open http://127.0.0.1:8081  (host header gitlab.local if needed)."
echo "v1 <-> v2: edit the copy in GitLab (or p3/confs/gitops + re-run this push)."
echo "curl http://localhost:8888/"
