#!/usr/bin/env bash
# =============================================================================
# Задание 4, шаг 3. Создание пользователей кластера Kubernetes (Minikube).
#
# Пользователи аутентифицируются по клиентским X.509-сертификатам:
#   CN = имя пользователя, O = группа пользователя (одна или несколько).
# Сертификат подписывается CA кластера через Kubernetes CSR API
# (signerName kubernetes.io/kube-apiserver-client), поэтому ключ CA
# не нужно копировать из Minikube. Срок действия сертификата — 90 дней.
#
# Требования: minikube start (пустой кластер), kubectl, openssl, bash
# (Linux/macOS или Git Bash/WSL на Windows).
# Запуск: ./01-create-users.sh
# =============================================================================
set -euo pipefail

# Git Bash на Windows иначе превращает "/CN=..." в путь к файлу.
export MSYS_NO_PATHCONV=1

CERT_DIR="${CERT_DIR:-./users-certs}"
CERT_TTL_SECONDS="${CERT_TTL_SECONDS:-7776000}"   # 90 дней
mkdir -p "$CERT_DIR"

# Имя кластера и admin-контекст из текущего kubeconfig (обычно "minikube").
ADMIN_CONTEXT="$(kubectl config current-context)"
CLUSTER_NAME="$(kubectl config view --minify -o jsonpath='{.clusters[0].name}')"
echo ">> Кластер: ${CLUSTER_NAME}, admin-контекст: ${ADMIN_CONTEXT}"

# create_user <имя> <группа1> [группа2 ...]
create_user() {
  local user="$1"; shift
  local subj="/CN=${user}"
  local group
  for group in "$@"; do subj="${subj}/O=${group}"; done

  echo ">> Пользователь ${user}, группы: $*"

  # 1. Закрытый ключ и запрос на сертификат.
  openssl genrsa -out "${CERT_DIR}/${user}.key" 2048 2>/dev/null
  openssl req -new -key "${CERT_DIR}/${user}.key" -subj "${subj}" \
    -out "${CERT_DIR}/${user}.csr"

  # 2. CertificateSigningRequest в Kubernetes.
  kubectl delete csr "${user}" --ignore-not-found >/dev/null
  cat <<CSR | kubectl apply -f -
apiVersion: certificates.k8s.io/v1
kind: CertificateSigningRequest
metadata:
  name: ${user}
  labels:
    app.kubernetes.io/part-of: propdevelopment-rbac
spec:
  request: $(base64 < "${CERT_DIR}/${user}.csr" | tr -d '\n')
  signerName: kubernetes.io/kube-apiserver-client
  expirationSeconds: ${CERT_TTL_SECONDS}
  usages:
    - client auth
CSR

  # 3. Одобрение запроса и получение подписанного сертификата.
  kubectl certificate approve "${user}"
  local cert=""
  for _ in $(seq 1 30); do
    cert="$(kubectl get csr "${user}" -o jsonpath='{.status.certificate}')"
    [ -n "${cert}" ] && break
    sleep 1
  done
  if [ -z "${cert}" ]; then
    echo "!! Сертификат для ${user} не выдан" >&2
    exit 1
  fi
  echo "${cert}" | base64 --decode > "${CERT_DIR}/${user}.crt"

  # 4. Учётные данные и контекст в kubeconfig.
  kubectl config set-credentials "${user}" \
    --client-certificate="${CERT_DIR}/${user}.crt" \
    --client-key="${CERT_DIR}/${user}.key" \
    --embed-certs=true >/dev/null
  kubectl config set-context "${user}" \
    --cluster="${CLUSTER_NAME}" --user="${user}" >/dev/null
  echo "   контекст kubeconfig: ${user}"
}

# -----------------------------------------------------------------------------
# Пользователи. Группы соответствуют таблице ролей (roles.md).
# -----------------------------------------------------------------------------
# Бизнес-аналитик: только просмотр ресурсов кластера.
create_user "anna.analyst"    "propdev:viewers"
# DevOps-инженер платформенной команды: настройка кластера.
create_user "pavel.devops"    "propdev:cluster-operators"
# Инженер информационной безопасности: привилегированные действия (секреты, RBAC).
create_user "irina.security"  "propdev:security-admins"
# Аудитор ИБ: просмотр ресурсов и RBAC-политик без доступа к секретам.
create_user "oleg.auditor"    "propdev:security-auditors"
# Разработчик команды ЖКУ: работа только в namespace housing.
create_user "sergey.housing"  "propdev:dev-housing"
# Тимлид команды продаж: разработка и управление секретами в namespace sales.
create_user "maria.sales"     "propdev:dev-sales" "propdev:leads-sales"
# Разработчик команды «Умный дом»: работа только в namespace smart-home.
create_user "dmitry.smarthome" "propdev:dev-smart-home"

kubectl config use-context "${ADMIN_CONTEXT}" >/dev/null
echo ">> Готово. Пользователи созданы, текущий контекст: ${ADMIN_CONTEXT}"
echo "   Ключи и сертификаты: ${CERT_DIR} (не коммитить в репозиторий!)"
