# ЛР 54. Настройка сбора системных и прикладных метрик

18.12.2026. Выделенный Linux-стенд CloudLabs (WSL2), Docker Compose. Из предоставленного архива развёрнут контур `deploy/monitor54-56`. Локально установлены официальные фиксированные версии `prom/prometheus:v3.5.2` и `grafana/grafana:12.2.1`. Отдельные согласованные преподавателем теги не предоставлялись. В .env задан случайный пароль, права 600, файл исключён из Git. Exporter не требует внешних зависимостей Python. Для HTTPS используется CA учебного стенда, имя cloudapp.test разрешается в адрес Nginx. Порты 9108, 9090 и 3000 привязаны к 127.0.0.1. Windows открывает интерфейсы через локальную переадресацию WSL.

## Измерения

Опрос каждые 15 с. `system` → `http://127.0.0.1:9108/system`, `application` → `http://127.0.0.1:9108/application`. Оба job UP, `up=1`. Хранилище Prometheus — именованный том, срок 1 сутки.

| UTC 18.12.2026 | CPU, % | RAM, % | Диск, % | API 0/1 | Проба, мс | HTTP |
|---|---:|---:|---:|---:|---:|---:|
| 13:26:10 | 2,45 | 7,87 | 0,39 | 1 | 4,03 | 200 |
| 13:26:30 | 2,24 | 7,60 | 0,39 | 1 | 5,50 | 200 |
| 13:26:50 | 1,36 | 7,78 | 0,39 | 1 | 4,22 | 200 |

CPU: `100*(1-rate(lab_cpu_idle_ticks_total[1m])/rate(lab_cpu_total_ticks_total[1m]))`. RAM и диск: соответствующий ratio × 100. Проба: seconds × 1000. Метки времени scrape в JSON подтверждают разные измерения у обеих целей. API во всех трёх случаях вернул 200, `lab_api_probe_success=1`. UP относится только к опросу exporter. Внешняя проба проверяет HTTPS-запрос GET /status, её длительность включает сеть и TLS. Это выборочные проверки без нагрузки.

![Prometheus Targets](../../evidence/labs54-55/targets54.png)

## СРСП

Счётчик `http_requests_total` (запросы) с метками method, route (шаблон маршрута), status_code. Middleware увеличивает счётчик после завершения HTTP-запроса, включая обработанный 5xx. RPS: `sum(rate(http_requests_total[5m]))`. Доля 5xx: `100*sum(rate(http_requests_total{status_code=~"5.."}[5m]))/sum(rate(http_requests_total[5m]))` в процентах. При нулевой суммарной скорости результат неизвестен. Маршруты нормализуются, динамические ID, имена, токены и параметры запроса исключаются из меток. Для p95 нужен histogram длительностей всех инструментированных запросов.

Протокол: [metrics.json](../../evidence/labs54-55/metrics.json). Источники: [system](../../evidence/labs54-55/system54.png), [application](../../evidence/labs54-55/application54.png).

## Возобновление стенда

Комплект распакован в `/root/monitor54-56`. При перезапуске WSL убедиться, что cloudapp.test указывает на актуальный адрес Linux/Nginx, CA доступен. Из каталога выполнить `docker compose -p cloudapp-mon config --quiet` и `docker compose -p cloudapp-mon up -d --no-build --pull never prometheus grafana`. При остановленном exporter запустить `python3 exporter.py --url https://cloudapp.test/status --ca /root/monitor54-56/cloudapp-lab-ca.crt` в отдельном сеансе. Данные Prometheus и Grafana остаются в именованных томах.
