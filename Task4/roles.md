# Ролевая модель доступа к Kubernetes PropDevelopment

## Принципы

1. **Наименьшие привилегии.** Каждая группа получает только нужные ей права. Просмотр `secrets` — привилегированное действие, доступное только службе ИБ, а также тимлидам в namespace их собственной команды.
2. **Разграничение по оргструктуре.** Namespace повторяют группы сервисов с C4-диаграммы контейнеров (задания 1–3). Команды разработки получают права только в своём namespace, через `RoleBinding`.
3. **Права выдаются группам, а не людям.** Группа задаётся полем `O` в клиентском сертификате пользователя. Новому сотруднику достаточно выпустить сертификат с нужной группой.
4. **Разделение обязанностей.** Тот, кто настраивает кластер (DevOps), не видит секреты и не управляет RBAC. Тот, кто управляет RBAC и секретами (ИБ), является отдельной группой, а аудит проводит третья группа.

### Namespace

| Namespace | Что размещается | Категория данных (задание 1) |
|-----------|-----------------|------------------------------|
| `sales` | Витрина продаж, client-mart-estate-app, client-mart-app, client-tour-app, client-crm-app | Конфиденциальные |
| `housing` | Витрина сервисов для собственников (backend), tenant-core-app, CRM ЖКУ | Конфиденциальные |
| `smart-home` | smart-home-app, smart-home-gateway, media-relay (задание 3) | Конфиденциальные |
| `finance` | accountant-service | Конфиденциальные |
| `data-platform` | CDC-коннекторы, сервисы DWH и BI | Конфиденциальные |
| `security` | Keycloak (auth-service), Vault | Секретные |

## Таблица ролей

| Роль | Права роли | Группы пользователей |
| --- | --- | --- |
| `propdev-cluster-viewer` (ClusterRole + ClusterRoleBinding) | Только просмотр (`get`, `list`, `watch`) во всех namespace: namespaces, nodes, pods, services, endpoints, events, PV/PVC, deployments, statefulsets, daemonsets, replicasets, jobs, cronjobs, HPA, ingresses, networkpolicies, PDB, storageclasses, метрики. **Нет доступа** к secrets, configmaps, логам подов и exec, потому что логи и конфигурации могут содержать ПДн и внутренние данные | `propdev:viewers` — бизнес-аналитики, BI-аналитики, менеджеры проектов, служба поддержки первой линии |
| `propdev-cluster-operator` (ClusterRole + ClusterRoleBinding) | **Настройка кластера.** Полное управление (`create`, `update`, `patch`, `delete`) namespaces, нагрузками (deployments, statefulsets, daemonsets, jobs, cronjobs), services, configmaps, ingresses, networkpolicies, PV/PVC, storageclasses, квотами, limitranges, HPA, PDB, CRD и serviceaccounts. Обслуживание узлов (cordon, drain, eviction) и чтение логов подов. **Нет доступа** к secrets, RBAC и `pods/exec` | `propdev:cluster-operators` — DevOps и платформенная команда (SRE) |
| `propdev-security-admin` (ClusterRole + ClusterRoleBinding) | **Привилегированные действия.** Чтение всех ресурсов кластера. Просмотр и управление secrets и serviceaccounts, выпуск токенов. Управление RBAC (roles, bindings, `bind`, `escalate`). Одобрение CSR пользователей. NetworkPolicy. `pods/exec` и логи для расследования инцидентов | `propdev:security-admins` — служба информационной безопасности (2–3 сотрудника) |
| `propdev-security-auditor` (ClusterRole + ClusterRoleBinding) | Только просмотр RBAC-политик (roles, bindings), CSR, serviceaccounts, ресурсов кластера и событий. **Нет доступа** к secrets и изменениям | `propdev:security-auditors` — внутренний аудит ИБ, внешние аудиторы на время проверки |
| `propdev-namespace-developer` (ClusterRole + **RoleBinding** в namespace команды) | В **своём** namespace: управление pods, deployments, statefulsets, replicasets, jobs, cronjobs, services, configmaps, PVC, HPA, ingresses. Чтение логов и `port-forward`. **Нет доступа** к secrets, `pods/exec`, RBAC и другим namespace | `propdev:dev-sales` → `sales`<br>`propdev:dev-housing` → `housing`<br>`propdev:dev-smart-home` → `smart-home`<br>`propdev:dev-finance` → `finance`<br>`propdev:data-engineers` → `data-platform` |
| `propdev-namespace-secrets-manager` (ClusterRole + **RoleBinding** в namespace команды) | **Привилегированное действие в пределах своей команды.** Просмотр, создание, изменение и удаление secrets только в namespace своей команды | `propdev:leads-sales` → `sales`<br>`propdev:leads-housing` → `housing`<br>`propdev:leads-smart-home` → `smart-home`<br>`propdev:leads-finance` → `finance`<br>`propdev:leads-data` → `data-platform` |
| `cluster-admin` (встроенная роль, ClusterRoleBinding) | Полный доступ ко всему кластеру. Используется только для аварийного доступа (break-glass) | `propdev:break-glass` — постоянно пустая группа. Сертификат с этой группой выпускает служба ИБ на время инцидента (на несколько часов), и каждое использование фиксируется в аудите |

## Пользователи из скриптов

| Пользователь | Группы | Роль |
|--------------|--------|------|
| `anna.analyst` | `propdev:viewers` | Только просмотр ресурсов кластера |
| `pavel.devops` | `propdev:cluster-operators` | Настройка кластера |
| `irina.security` | `propdev:security-admins` | Привилегированные действия (секреты, RBAC) |
| `oleg.auditor` | `propdev:security-auditors` | Аудит RBAC без доступа к секретам |
| `sergey.housing` | `propdev:dev-housing` | Разработчик, только namespace `housing` |
| `maria.sales` | `propdev:dev-sales`, `propdev:leads-sales` | Тимлид: разработка и секреты в `sales` |
| `dmitry.smarthome` | `propdev:dev-smart-home` | Разработчик, только namespace `smart-home` |

## Скрипты

Скрипты запускаются по порядку на пустом Minikube (`minikube start`) из admin-контекста `minikube`. Подходит bash: Linux, macOS, Git Bash или WSL на Windows.

| Файл | Шаг задания | Что делает |
|------|-------------|-----------|
| `01-create-users.sh` | 3 | Генерирует ключи, создаёт CSR с группами (`O=`), одобряет их через Kubernetes CSR API и добавляет пользователей и контексты в kubeconfig |
| `02-create-roles.sh` | 4 | Создаёт namespace по оргструктуре и шесть ролей (ClusterRole) из таблицы |
| `03-bind-roles.sh` | 5 | Связывает группы с ролями (ClusterRoleBinding и RoleBinding) и проверяет права через `kubectl auth can-i` |

```bash
minikube start
./01-create-users.sh
./02-create-roles.sh
./03-bind-roles.sh
kubectl --context=anna.analyst get pods -A          # разрешено
kubectl --context=anna.analyst get secrets -n sales # Forbidden
```

Каталог `users-certs/` с ключами пользователей нельзя коммитить в репозиторий.
