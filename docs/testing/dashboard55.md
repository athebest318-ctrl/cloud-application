# ЛР 55. Создание панели мониторинга состояния облачной системы

18.12.2026. Grafana 12.2.1 запущена в контуре CloudLabs из ЛР 54. Источник Prometheus, UID `cloudapp-prometheus`, адрес `http://127.0.0.1:9090`, доступ через сервер Grafana. Проверка API источника вернула OK. Дашборд `Cloud Application – учебный стенд` сохранён с UID `cloudapp-lr55`; диапазон Last 5 minutes (UTC), автообновление 15s.

| Панель | Запрос | Вид / единица |
|---|---|---|
| CPU | `100*(1-rate(lab_cpu_idle_ticks_total[1m])/rate(lab_cpu_total_ticks_total[1m]))` | Time series, % |
| Память и диск | `100*lab_memory_used_ratio`, `100*lab_disk_used_ratio` | Time series, % |
| Доступность API | `lab_api_probe_success` | Stat, 0/1 |
| Длительность пробы | `1000*lab_api_probe_duration_seconds` | Time series, мс |
| Актуальность источников | `up{job=~"system|application"}` | Stat, две серии |

No data для отсутствующей серии. Stat использует Last (not null) на коротком интервале. Зелёный при 1, красный при 0. CPU, память и диск без нормативных порогов.

## Сверка значений

| Панель | Значение в 13:27:36 UTC | Сверка с Prometheus |
|---|---|---|
| CPU | 1,35 % | Совпало |
| Память и диск | RAM 7,79 %, диск 0,39 % | Совпало |
| API | 1, HTTP 200 | Совпало |
| Длительность | 3,98 мс | Совпало |

Прокси Grafana и прямые запросы Prometheus сравнивались для одинаковых PromQL и времени дважды с интервалом 65 с. В браузере наблюдение длилось 65 с (13:27:11–13:28:16 UTC), успешно обработано 25 запросов данных Grafana. Дополнительно безопасный GET /status с CA вернул 200 и status=ok. Графики обновились, обе цели показывали 1 — UP. Нагрузка не создавалась.

![Дашборд после наблюдения](../../evidence/labs54-55/dashboard55.png)

[Экспорт JSON](dashboard55.json) получен через API сохранённого dashboard, без паролей. При импорте нужен источник Prometheus с UID `cloudapp-prometheus`. [Сверка](../../evidence/labs54-55/dashboard-check.json), [наблюдение](../../evidence/labs54-55/ui-observation.json), [проверка источника](../../evidence/labs54-55/grafana-health.json).
