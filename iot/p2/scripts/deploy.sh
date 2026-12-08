#!/usr/bin/env bash
set -euo pipefail

# Apply the three apps and the Ingress, then test the Host routing.

SERVER_IP="$1"
export KUBECONFIG=/etc/rancher/k3s/k3s.yaml

echo "waiting for Traefik (Ingress controller)"
timeout 300 sh -c 'until kubectl -n kube-system get deploy traefik >/dev/null 2>&1; do sleep 2; done'
kubectl -n kube-system rollout status deploy/traefik --timeout=300s

for manifest in app1 app2 app3 ingress; do
  kubectl apply -f "/tmp/confs/${manifest}.yaml"
done
for app in app1 app2 app3; do
  kubectl rollout status "deploy/${app}" --timeout=300s
done

# Each Host header must reach its app; anything else reaches app3.
for pair in app1.com:app1 app2.com:app2 other.com:app3; do
  host="${pair%:*}"
  app="${pair#*:}"
  if ! timeout 120 sh -c "until curl -fs -H 'Host: ${host}' http://${SERVER_IP}/ | grep -q '<h1>${app}</h1>'; do sleep 2; done"; then
    echo "error: Host ${host} does not reach ${app}" >&2
    exit 1
  fi
  echo "ok  Host ${host} -> ${app}"
done

kubectl get deploy,svc,ingress
