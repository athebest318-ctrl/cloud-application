# Runbook учебной копии Cloud Application

## Предусловия

Работать только в выделенной копии, согласованной преподавателем. Убедиться, что /root/cloudapp-lr57 — отдельный каталог и Compose-проект, нет внешних томов, рабочих данных и неизвестных bind-mount. При расхождении остановиться. Не выполнять down -v, prune и непроверенные миграции. Секреты и CA — по [инструкции подготовки](../../deploy/lr57/README.md).

## Запуск

```sh
cd /root/cloudapp-lr57
dc() { docker compose -p cloudapp-lr57 -f compose.yaml "$@"; }
git rev-parse --short HEAD # в исходном клоне, если рабочий каталог — копия
dc config --quiet
dc config --services
dc config --images
dc up -d --no-build --pull never
dc ps -a
dc logs --since 5m --tail 30 -t app
```

Проверить db и notification healthy, migrate exit 0, app healthy. Запустить отдельный Nginx только если это разрешено и его PID/порты свободны; см. README подготовки. Если состояние неожиданное, не выполнять повторные команды вслепую.

## Приёмка

```sh
curl --resolve cloudapp.test:8457:127.0.0.1 --cacert /root/monitor54-56/cloudapp-lab-ca.crt --max-time 5 -i https://cloudapp.test:8457/status
curl --resolve cloudapp.test:8457:127.0.0.1 --cacert /root/monitor54-56/cloudapp-lab-ca.crt --max-time 5 -i https://cloudapp.test:8457/auth/me
```

Ожидаются 200 и 401 соответственно, согласно OpenAPI. Через Swagger прочитать только согласованную тестовую запись, сравнить идентификатор и поля, не выводить токен. Проверить последние журналы и метрики. Если настроен контур мониторинга, запросы up{job="system"}, up{job="application"} должны давать 1, lab_api_probe_success — 1 для именно этого адреса. При отсутствии контура — BLOCKED, допускается ручное наблюдение.

## Диагностика и восстановление

```sh
date -u
dc ps -a
dc logs --since 10m --tail 40 -t app
dc logs --since 10m --tail 20 -t db
ID=$(dc ps -aq app)
if [ -n "$ID" ]; then
  docker inspect -f '{{.State.Status}} {{.State.ExitCode}} {{.State.FinishedAt}}' "$ID"
fi
# Только если db работает:
dc exec -T db pg_isready
```

Если преподаватель подтвердил остановленный существующий app и исправные зависимости, выполнить dc start app. Проверить ps, /status, контрольную запись, журнал и метрики; повторить через минуту. Отметить UTC обнаружения, начала восстановления и успешной приёмки. При неизвестной причине, повторном выходе, неожиданной схеме или нарушении данных — остановиться и передать проблему преподавателю. Только после функционального чтения считать восстановление подтверждённым. Выпуск и откат — [ЛР 59](../testing/release59.md). Системные журналы ограничить необходимым фрагментом.
