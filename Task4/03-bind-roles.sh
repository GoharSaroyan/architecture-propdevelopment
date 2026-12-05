#!/usr/bin/env bash
# =============================================================================
# Задание 4, шаг 5. Связывание пользователей (групп) с ролями.
#
# Роли привязываются к ГРУППАМ (поле O в сертификате), а не к отдельным
# пользователям: новому сотруднику достаточно выпустить сертификат с нужной
# группой, привязки менять не нужно.
#   - кластерные роли    -> ClusterRoleBinding
#   - командные роли     -> RoleBinding в namespace своей команды
#
# Запуск под admin-контекстом minikube после 01 и 02: ./03-bind-roles.sh
# =============================================================================
set -euo pipefail

cluster_binding() {   # <binding> <clusterrole> <group>
  cat <<YAML | kubectl apply -f -
apiVersion: rbac.authorization.k8s.io/v1
kind: ClusterRoleBinding
metadata:
  name: $1
  labels: {app.kubernetes.io/part-of: propdevelopment-rbac}
roleRef:
  apiGroup: rbac.authorization.k8s.io
  kind: ClusterRole
  name: $2
subjects:
  - apiGroup: rbac.authorization.k8s.io
    kind: Group
    name: $3
YAML
}

namespace_binding() { # <namespace> <binding> <clusterrole> <group>
  cat <<YAML | kubectl apply -f -
apiVersion: rbac.authorization.k8s.io/v1
kind: RoleBinding
metadata:
  name: $2
  namespace: $1
  labels: {app.kubernetes.io/part-of: propdevelopment-rbac}
roleRef:
  apiGroup: rbac.authorization.k8s.io
  kind: ClusterRole
  name: $3
subjects:
  - apiGroup: rbac.authorization.k8s.io
    kind: Group
    name: $4
YAML
}

echo ">> Кластерные привязки"
cluster_binding propdev-viewers            propdev-cluster-viewer    propdev:viewers
cluster_binding propdev-cluster-operators  propdev-cluster-operator  propdev:cluster-operators
cluster_binding propdev-security-admins    propdev-security-admin    propdev:security-admins
cluster_binding propdev-security-auditors  propdev-security-auditor  propdev:security-auditors
# Аварийный доступ (break-glass): полный cluster-admin. В группе постоянно
# нет пользователей; сертификат выпускается службой ИБ на время инцидента.
cluster_binding propdev-break-glass        cluster-admin             propdev:break-glass

echo ">> Привязки команд разработки к своим namespace"
namespace_binding sales         dev-sales-developers       propdev-namespace-developer       propdev:dev-sales
namespace_binding housing       dev-housing-developers     propdev-namespace-developer       propdev:dev-housing
namespace_binding smart-home    dev-smart-home-developers  propdev-namespace-developer       propdev:dev-smart-home
namespace_binding finance       dev-finance-developers     propdev-namespace-developer       propdev:dev-finance
namespace_binding data-platform data-engineers             propdev-namespace-developer       propdev:data-engineers

echo ">> Управление secrets тимлидами в своих namespace"
namespace_binding sales         leads-sales-secrets        propdev-namespace-secrets-manager propdev:leads-sales
namespace_binding housing       leads-housing-secrets      propdev-namespace-secrets-manager propdev:leads-housing
namespace_binding smart-home    leads-smart-home-secrets   propdev-namespace-secrets-manager propdev:leads-smart-home
namespace_binding finance       leads-finance-secrets      propdev-namespace-secrets-manager propdev:leads-finance
namespace_binding data-platform leads-data-secrets         propdev-namespace-secrets-manager propdev:leads-data

# -----------------------------------------------------------------------------
# Проверка: ожидаемые разрешения (yes/no) для созданных пользователей.
# Admin-контекст minikube может имперсонировать пользователей (--as).
# Подресурсы (log, exec) проверяются через --subresource: форма "pods/exec"
# означает для kubectl pod с именем "exec", а не подресурс.
# -----------------------------------------------------------------------------
check() {  # <ожидание> <user> <group...> -- <аргументы can-i>
  local expected="$1" user="$2"; shift 2
  local groups=()
  while [ "$1" != "--" ]; do groups+=("--as-group=$1"); shift; done; shift
  local result
  result="$(kubectl auth can-i "$@" --as="$user" "${groups[@]}" 2>/dev/null || true)"
  local mark="OK  "; [ "$result" = "$expected" ] || mark="FAIL"
  printf '%s %-17s %-48s ожидалось=%-3s получено=%s\n' "$mark" "$user" "$*" "$expected" "$result"
}

echo ">> Проверка прав"
check yes anna.analyst     propdev:viewers            -- list pods --all-namespaces
check no  anna.analyst     propdev:viewers            -- get secrets -n sales
check no  anna.analyst     propdev:viewers            -- create deployments -n sales
check yes pavel.devops     propdev:cluster-operators  -- create deployments -n housing
check yes pavel.devops     propdev:cluster-operators  -- create namespaces
check no  pavel.devops     propdev:cluster-operators  -- get secrets -n security
check no  pavel.devops     propdev:cluster-operators  -- create clusterrolebindings
check yes irina.security   propdev:security-admins    -- get secrets -n security
check yes irina.security   propdev:security-admins    -- create rolebindings -n sales
check yes oleg.auditor     propdev:security-auditors  -- list clusterrolebindings
check no  oleg.auditor     propdev:security-auditors  -- get secrets -n finance
check yes sergey.housing   propdev:dev-housing        -- create deployments -n housing
check no  sergey.housing   propdev:dev-housing        -- create deployments -n sales
check no  sergey.housing   propdev:dev-housing        -- get secrets -n housing
check yes maria.sales      propdev:dev-sales propdev:leads-sales -- get secrets -n sales
check no  maria.sales      propdev:dev-sales propdev:leads-sales -- get secrets -n finance
check yes dmitry.smarthome propdev:dev-smart-home     -- get pods --subresource=log -n smart-home
check no  dmitry.smarthome propdev:dev-smart-home     -- create pods --subresource=exec -n smart-home

echo ">> Готово. Проверить вручную: kubectl --context=anna.analyst get pods -A"
