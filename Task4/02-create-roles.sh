#!/usr/bin/env bash
# =============================================================================
# Задание 4, шаг 4. Создание namespace и ролей RBAC.
#
# Namespace отражают организационную структуру PropDevelopment
# (группы сервисов на C4-диаграмме контейнеров, задания 1–3).
# Роли описаны как ClusterRole. Кластерные роли связываются через
# ClusterRoleBinding, командные — через RoleBinding только в своём namespace
# (скрипт 03-bind-roles.sh).
#
# Запуск под admin-контекстом minikube: ./02-create-roles.sh
# =============================================================================
set -euo pipefail

echo ">> Namespace по организационной структуре"
cat <<'YAML' | kubectl apply -f -
apiVersion: v1
kind: Namespace
metadata:
  name: sales            # Группа сервисов для клиентов: витрина, client-*-app, CRM
  labels: {propdev/department: sales, propdev/data-class: confidential}
---
apiVersion: v1
kind: Namespace
metadata:
  name: housing          # Группа сервисов ЖКУ: tenant-core-app, CRM собственников
  labels: {propdev/department: housing, propdev/data-class: confidential}
---
apiVersion: v1
kind: Namespace
metadata:
  name: smart-home       # Сервисы «Умный дом» (задание 3)
  labels: {propdev/department: housing, propdev/data-class: confidential}
---
apiVersion: v1
kind: Namespace
metadata:
  name: finance          # Бухгалтерия: accountant-service
  labels: {propdev/department: finance, propdev/data-class: confidential}
---
apiVersion: v1
kind: Namespace
metadata:
  name: data-platform    # DWH, CDC-коннекторы, BI
  labels: {propdev/department: data, propdev/data-class: confidential}
---
apiVersion: v1
kind: Namespace
metadata:
  name: security         # Keycloak, Vault, шлюзы (секретные данные)
  labels: {propdev/department: security, propdev/data-class: secret}
YAML

echo ">> Роли"
cat <<'YAML' | kubectl apply -f -
# -----------------------------------------------------------------------------
# 1. propdev-cluster-viewer — только просмотр ресурсов кластера.
#    Без secrets, configmaps (конфигурации = внутренние данные), логов и exec
#    (логи могут содержать ПДн).
# -----------------------------------------------------------------------------
apiVersion: rbac.authorization.k8s.io/v1
kind: ClusterRole
metadata:
  name: propdev-cluster-viewer
  labels: {app.kubernetes.io/part-of: propdevelopment-rbac}
rules:
  - apiGroups: [""]
    resources: [namespaces, nodes, pods, services, endpoints, events,
                persistentvolumes, persistentvolumeclaims, replicationcontrollers,
                resourcequotas, limitranges]
    verbs: [get, list, watch]
  - apiGroups: [apps]
    resources: [deployments, statefulsets, daemonsets, replicasets]
    verbs: [get, list, watch]
  - apiGroups: [batch]
    resources: [jobs, cronjobs]
    verbs: [get, list, watch]
  - apiGroups: [autoscaling]
    resources: [horizontalpodautoscalers]
    verbs: [get, list, watch]
  - apiGroups: [networking.k8s.io]
    resources: [ingresses, ingressclasses, networkpolicies]
    verbs: [get, list, watch]
  - apiGroups: [policy]
    resources: [poddisruptionbudgets]
    verbs: [get, list, watch]
  - apiGroups: [storage.k8s.io]
    resources: [storageclasses]
    verbs: [get, list, watch]
  - apiGroups: [metrics.k8s.io]
    resources: [pods, nodes]
    verbs: [get, list]
---
# -----------------------------------------------------------------------------
# 2. propdev-cluster-operator — настройка кластера (DevOps / платформа).
#    Управляет namespace, нагрузками, сетью, хранилищами, квотами, узлами.
#    НЕ читает secrets, НЕ меняет RBAC, НЕ делает exec в контейнеры.
# -----------------------------------------------------------------------------
apiVersion: rbac.authorization.k8s.io/v1
kind: ClusterRole
metadata:
  name: propdev-cluster-operator
  labels: {app.kubernetes.io/part-of: propdevelopment-rbac}
rules:
  - apiGroups: [""]
    resources: [namespaces, pods, services, endpoints, configmaps,
                persistentvolumes, persistentvolumeclaims, replicationcontrollers,
                resourcequotas, limitranges, serviceaccounts]
    verbs: [get, list, watch, create, update, patch, delete]
  - apiGroups: [""]
    resources: [nodes]
    verbs: [get, list, watch, update, patch]      # cordon / drain / метки
  - apiGroups: [""]
    resources: [pods/log, events]
    verbs: [get, list, watch]
  - apiGroups: [""]
    resources: [pods/eviction]
    verbs: [create]
  - apiGroups: [apps]
    resources: [deployments, statefulsets, daemonsets, replicasets,
                deployments/scale, statefulsets/scale]
    verbs: [get, list, watch, create, update, patch, delete]
  - apiGroups: [batch]
    resources: [jobs, cronjobs]
    verbs: [get, list, watch, create, update, patch, delete]
  - apiGroups: [autoscaling]
    resources: [horizontalpodautoscalers]
    verbs: [get, list, watch, create, update, patch, delete]
  - apiGroups: [networking.k8s.io]
    resources: [ingresses, ingressclasses, networkpolicies]
    verbs: [get, list, watch, create, update, patch, delete]
  - apiGroups: [policy]
    resources: [poddisruptionbudgets]
    verbs: [get, list, watch, create, update, patch, delete]
  - apiGroups: [storage.k8s.io]
    resources: [storageclasses]
    verbs: [get, list, watch, create, update, patch, delete]
  - apiGroups: [apiextensions.k8s.io]
    resources: [customresourcedefinitions]
    verbs: [get, list, watch, create, update, patch, delete]
  - apiGroups: [metrics.k8s.io]
    resources: [pods, nodes]
    verbs: [get, list]
---
# -----------------------------------------------------------------------------
# 3. propdev-security-admin — привилегированные действия (служба ИБ).
#    Просмотр и управление secrets, управление RBAC, сервисными аккаунтами,
#    одобрение сертификатов пользователей, exec для расследования инцидентов.
# -----------------------------------------------------------------------------
apiVersion: rbac.authorization.k8s.io/v1
kind: ClusterRole
metadata:
  name: propdev-security-admin
  labels: {app.kubernetes.io/part-of: propdevelopment-rbac}
rules:
  - apiGroups: ["*"]
    resources: ["*"]
    verbs: [get, list, watch]
  - apiGroups: [""]
    resources: [secrets, serviceaccounts]
    verbs: [get, list, watch, create, update, patch, delete]
  - apiGroups: [""]
    resources: [serviceaccounts/token]
    verbs: [create]
  - apiGroups: [""]
    resources: [pods/exec, pods/log]
    verbs: [get, create]
  - apiGroups: [rbac.authorization.k8s.io]
    resources: [roles, rolebindings, clusterroles, clusterrolebindings]
    verbs: [get, list, watch, create, update, patch, delete, bind, escalate]
  - apiGroups: [certificates.k8s.io]
    resources: [certificatesigningrequests, certificatesigningrequests/approval]
    verbs: [get, list, watch, create, update, patch, delete]
  - apiGroups: [certificates.k8s.io]
    resources: [signers]
    resourceNames: [kubernetes.io/kube-apiserver-client]
    verbs: [approve]
  - apiGroups: [networking.k8s.io]
    resources: [networkpolicies]
    verbs: [get, list, watch, create, update, patch, delete]
---
# -----------------------------------------------------------------------------
# 4. propdev-security-auditor — аудит конфигурации безопасности.
#    Видит ресурсы, RBAC-политики и события, но НЕ видит secrets.
# -----------------------------------------------------------------------------
apiVersion: rbac.authorization.k8s.io/v1
kind: ClusterRole
metadata:
  name: propdev-security-auditor
  labels: {app.kubernetes.io/part-of: propdevelopment-rbac}
rules:
  - apiGroups: [rbac.authorization.k8s.io]
    resources: [roles, rolebindings, clusterroles, clusterrolebindings]
    verbs: [get, list, watch]
  - apiGroups: [""]
    resources: [namespaces, nodes, pods, services, endpoints, events,
                serviceaccounts, persistentvolumes, persistentvolumeclaims,
                resourcequotas, limitranges]
    verbs: [get, list, watch]
  - apiGroups: [apps]
    resources: [deployments, statefulsets, daemonsets, replicasets]
    verbs: [get, list, watch]
  - apiGroups: [networking.k8s.io]
    resources: [ingresses, networkpolicies]
    verbs: [get, list, watch]
  - apiGroups: [certificates.k8s.io]
    resources: [certificatesigningrequests]
    verbs: [get, list, watch]
---
# -----------------------------------------------------------------------------
# 5. propdev-namespace-developer — разработчик команды в СВОЁМ namespace.
#    Выдаётся только через RoleBinding (не ClusterRoleBinding).
#    Деплой, логи, port-forward. Без secrets, без exec, без RBAC.
# -----------------------------------------------------------------------------
apiVersion: rbac.authorization.k8s.io/v1
kind: ClusterRole
metadata:
  name: propdev-namespace-developer
  labels: {app.kubernetes.io/part-of: propdevelopment-rbac}
rules:
  - apiGroups: [""]
    resources: [pods, services, endpoints, configmaps, persistentvolumeclaims, events]
    verbs: [get, list, watch, create, update, patch, delete]
  - apiGroups: [""]
    resources: [pods/log]
    verbs: [get, list, watch]
  - apiGroups: [""]
    resources: [pods/portforward]
    verbs: [create]
  - apiGroups: [apps]
    resources: [deployments, statefulsets, replicasets, deployments/scale]
    verbs: [get, list, watch, create, update, patch, delete]
  - apiGroups: [batch]
    resources: [jobs, cronjobs]
    verbs: [get, list, watch, create, update, patch, delete]
  - apiGroups: [autoscaling]
    resources: [horizontalpodautoscalers]
    verbs: [get, list, watch, create, update, patch, delete]
  - apiGroups: [networking.k8s.io]
    resources: [ingresses]
    verbs: [get, list, watch, create, update, patch, delete]
---
# -----------------------------------------------------------------------------
# 6. propdev-namespace-secrets-manager — тимлид команды: управление secrets
#    только в СВОЁМ namespace (привилегированное действие по оргструктуре).
# -----------------------------------------------------------------------------
apiVersion: rbac.authorization.k8s.io/v1
kind: ClusterRole
metadata:
  name: propdev-namespace-secrets-manager
  labels: {app.kubernetes.io/part-of: propdevelopment-rbac}
rules:
  - apiGroups: [""]
    resources: [secrets]
    verbs: [get, list, watch, create, update, patch, delete]
YAML

echo ">> Готово. Созданные роли:"
kubectl get clusterroles -l app.kubernetes.io/part-of=propdevelopment-rbac
