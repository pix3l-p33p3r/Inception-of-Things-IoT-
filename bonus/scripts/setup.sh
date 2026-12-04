#!/usr/bin/env bash
set -euo pipefail

# Create a public project in the local GitLab, push the p3 manifests to it and
# point Argo CD at it.
#   setup.sh          create the project and retarget Argo CD
#   setup.sh v1|v2    change the image tag in the GitLab repository

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
BONUS="${ROOT}/bonus"
# shellcheck source=/dev/null
source "${BONUS}/confs/gitlab.env"

ACTION="${1:-sync}"
WEB_SVC="${HELM_RELEASE}-webservice-default"
TOOLBOX="${HELM_RELEASE}-toolbox"

kubectl -n "${GITLAB_NS}" rollout status "deploy/${WEB_SVC}" --timeout=1200s
kubectl -n "${GITLAB_NS}" rollout status "deploy/${TOOLBOX}" --timeout=600s

echo "creating a one-day GitLab token for root (not saved)"
TOKEN="$(kubectl -n "${GITLAB_NS}" exec "deploy/${TOOLBOX}" -- gitlab-rails runner \
  "user = User.find_by_username('root'); puts user.personal_access_tokens.create!(name: 'iot-lab', scopes: [:api, :write_repository], expires_at: 1.day.from_now).token" \
  | tail -n 1)"

kubectl -n "${GITLAB_NS}" port-forward "svc/${WEB_SVC}" 8081:8181 >/dev/null 2>&1 &
PF_PID=$!
trap 'kill "${PF_PID}" >/dev/null 2>&1 || true' EXIT
API="http://127.0.0.1:8081/api/v4"
timeout 120 sh -c "until curl -fsS -o /dev/null http://127.0.0.1:8081/users/sign_in; do sleep 2; done"

if ! curl -fsS -o /dev/null --header "PRIVATE-TOKEN: ${TOKEN}" "${API}/projects/root%2F${PROJECT}"; then
  curl -fsS -o /dev/null --header "PRIVATE-TOKEN: ${TOKEN}" \
    --data "name=${PROJECT}&visibility=public" "${API}/projects"
fi

GITOPS_REPO_URL="http://oauth2:${TOKEN}@127.0.0.1:8081/root/${PROJECT}.git" \
  "${ROOT}/p3/scripts/gitops.sh" "${ACTION}" | sed "s|${TOKEN}|***|g"
rm -rf "${ROOT}/.tmp/gitops"

kubectl apply -f "${BONUS}/confs/application.yaml"
kubectl -n argocd annotate application elel-yak-playground \
  argocd.argoproj.io/refresh=normal --overwrite >/dev/null

echo
echo "GitLab UI:  kubectl -n ${GITLAB_NS} port-forward svc/${WEB_SVC} 8081:8181"
echo "            http://127.0.0.1:8081  user root"
echo "Password:   kubectl -n ${GITLAB_NS} get secret ${HELM_RELEASE}-gitlab-initial-root-password -o jsonpath='{.data.password}' | base64 -d"
