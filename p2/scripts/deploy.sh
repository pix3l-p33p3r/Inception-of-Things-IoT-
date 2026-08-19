#!/usr/bin/env bash
set -euo pipefail

# Apply the three Host-selected apps and the Ingress.

export KUBECONFIG=/etc/rancher/k3s/k3s.yaml

echo "waiting for Traefik (Ingress controller)"
for _ in $(seq 1 90); do
  if kubectl -n kube-system get deploy traefik >/dev/null 2>&1; then
    kubectl -n kube-system wait --for=condition=Available deploy/traefik --timeout=180s
    break
  fi
  sleep 2
done

kubectl apply -f /vagrant/confs/app1.yaml
kubectl apply -f /vagrant/confs/app2.yaml
kubectl apply -f /vagrant/confs/app3.yaml
kubectl apply -f /vagrant/confs/ingress.yaml

kubectl wait --for=condition=Available deploy/app1 deploy/app2 deploy/app3 --timeout=180s
kubectl get deploy,svc,ingress
echo "p2 apps are up. From the host:"
echo "  curl -H 'Host: app1.com' http://192.168.56.110"
echo "  curl -H 'Host: app2.com' http://192.168.56.110"
echo "  curl http://192.168.56.110"
