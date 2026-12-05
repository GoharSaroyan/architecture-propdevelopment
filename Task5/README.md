# Задание 5. Управление трафиком внутри кластера Kubernetes

В namespace `traffic-demo` развёрнуты четыре сервиса на образе nginx. У каждого есть метка-роль `role`. Сетевые политики (NetworkPolicy) разделяют трафик между API и UI: пары `front-end` ↔ `back-end-api` и `admin-front-end` ↔ `admin-back-end-api` могут обращаться только друг к другу.

## Файлы

| Файл | Назначение |
|------|------------|
| `deploy-services.sh` | Создаёт namespace, разворачивает четыре пода и Service (`kubectl run ... --labels role=... --expose --port 80`) и применяет все политики |
| `default-deny-ingress.yaml` | Запрещает весь входящий трафик ко всем подам namespace по умолчанию |
| `non-admin-api-allow.yaml` | Разрешает трафик в обе стороны между `front-end` и `back-end-api` |
| `admin-api-allow.yaml` | Разрешает трафик в обе стороны между `admin-front-end` и `admin-back-end-api` |
| `check-traffic.sh` | Запускает тестовые поды alpine с нужной меткой роли и проверяет доступность каждого сервиса (`wget --timeout=2`) |

## Логика

1. `default-deny-ingress`. Политика с `podSelector: {}` и `policyTypes: [Ingress]` запрещает любой входящий трафик к подам namespace.
2. Каждая политика «allow» выбирает один сервис по метке `role` и разрешает входящий трафик на TCP 80 только от его пары:
   - `back-end-api` ← `front-end`, `front-end` ← `back-end-api`;
   - `admin-back-end-api` ← `admin-front-end`, `admin-front-end` ← `admin-back-end-api`.
3. Остальной трафик запрещён, в том числе между обычной и админской парой и от любых других подов.

Исходящий трафик не ограничивается, поэтому DNS-запросы к kube-dns работают.

## Матрица разрешений

Строки — клиент, столбцы — сервис-получатель.

| Клиент \ Сервис | front-end | back-end-api | admin-front-end | admin-back-end-api |
|---|:---:|:---:|:---:|:---:|
| `front-end` | — | ✅ | ❌ | ❌ |
| `back-end-api` | ✅ | — | ❌ | ❌ |
| `admin-front-end` | ❌ | ❌ | — | ✅ |
| `admin-back-end-api` | ❌ | ❌ | ✅ | — |
| любой другой под | ❌ | ❌ | ❌ | ❌ |

## Запуск

Нужен CNI с поддержкой NetworkPolicy. Стандартный CNI Minikube политики не применяет.

```bash
minikube start --cni=calico
./deploy-services.sh
./check-traffic.sh
```

Ручная проверка:

```bash
kubectl -n traffic-demo run test-$RANDOM --rm -i -t --image=alpine --labels role=front-end -- sh
/ # wget -qO- --timeout=2 http://back-end-api-app        # ответ nginx (Welcome to nginx!)
/ # wget -qO- --timeout=2 http://admin-back-end-api-app  # wget: download timed out
```

## Результат проверки

Minikube v1.39.0, Kubernetes v1.37.0, CNI Calico. Вывод `./check-traffic.sh`:

```
OK   front-end            -> back-end-api-app         ожидалось=allow получено=allow
OK   back-end-api         -> front-end-app            ожидалось=allow получено=allow
OK   admin-front-end      -> admin-back-end-api-app   ожидалось=allow получено=allow
OK   admin-back-end-api   -> admin-front-end-app      ожидалось=allow получено=allow
OK   front-end            -> admin-back-end-api-app   ожидалось=deny  получено=deny
OK   admin-front-end      -> back-end-api-app         ожидалось=deny  получено=deny
OK   back-end-api         -> admin-front-end-app      ожидалось=deny  получено=deny
OK   admin-back-end-api   -> front-end-app            ожидалось=deny  получено=deny
OK   none                 -> back-end-api-app         ожидалось=deny  получено=deny
OK   none                 -> admin-back-end-api-app   ожидалось=deny  получено=deny
```
