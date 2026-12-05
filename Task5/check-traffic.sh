#!/usr/bin/env bash
# Задание 5. Проверка сетевых политик: тестовый под alpine запускается
# с меткой нужной роли и обращается к каждому сервису.
set -uo pipefail
NS="${NS:-traffic-demo}"

# check <роль клиента> <сервис> <ожидание: allow|deny>
check() {
  local role="$1" target="$2" expected="$3" got
  if kubectl -n "$NS" run "test-$RANDOM" --rm -i --restart=Never --image=alpine \
       --labels "role=${role}" --command -- \
       wget -qO- --timeout=2 "http://${target}" >/dev/null 2>&1; then got=allow; else got=deny; fi
  local mark="OK  "; [ "$got" = "$expected" ] || mark="FAIL"
  printf '%s %-20s -> %-24s ожидалось=%-5s получено=%s\n' "$mark" "$role" "$target" "$expected" "$got"
}

check front-end          back-end-api-app        allow
check back-end-api       front-end-app           allow
check admin-front-end    admin-back-end-api-app  allow
check admin-back-end-api admin-front-end-app     allow
check front-end          admin-back-end-api-app  deny
check admin-front-end    back-end-api-app        deny
check back-end-api       admin-front-end-app     deny
check admin-back-end-api front-end-app           deny
check none               back-end-api-app        deny
check none               admin-back-end-api-app  deny
