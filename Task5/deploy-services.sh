#!/usr/bin/env bash
# Задание 5. Развёртывание четырёх сервисов (nginx) с метками-ролями
# и применение сетевых политик в одном namespace.
# Нужен CNI с поддержкой NetworkPolicy, например: minikube start --cni=calico
set -euo pipefail
NS="${NS:-traffic-demo}"

kubectl create namespace "$NS" --dry-run=client -o yaml | kubectl apply -f -

for svc in front-end back-end-api admin-front-end admin-back-end-api; do
  kubectl -n "$NS" run "${svc}-app" --image=nginx --labels "role=${svc}" --expose --port 80
done
kubectl -n "$NS" wait --for=condition=Ready pod --all --timeout=180s

kubectl -n "$NS" apply -f default-deny-ingress.yaml
kubectl -n "$NS" apply -f non-admin-api-allow.yaml
kubectl -n "$NS" apply -f admin-api-allow.yaml
kubectl -n "$NS" get pods,svc,networkpolicy -o wide
