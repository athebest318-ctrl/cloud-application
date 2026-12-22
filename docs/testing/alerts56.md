# ЛР 56. Настройка мониторинга и уведомлений

19.12.2026, UTC. Учебный CloudLabs, Prometheus v3.5.2, Grafana 12.2.1, Alertmanager v0.29.0. Exporter и receiver запущены раздельными локальными процессами. Порты 9108, 9090, 3000, 9093 и 9199 слушают только 127.0.0.1. TLS-проба использует учебный CA. Исходный rules.yml сохранён в локальной копии rules-before56.yml. После проверки `promtool check rules` (SUCCESS: 2 rules found) Prometheus перезапущен.

| Правило | Условие | for |
|---|---|---|
| LabApiUnavailable | `lab_api_probe_success == 0` | 30s |
| LabScrapeUnavailable | `up{job=~"system|application"} == 0` | 30s |

Опрос и вычисление правил каждые 15s. Alertmanager группирует по alertname, group_wait 5s, group_interval 15s, repeat_interval 5m. Receiver lab направляет уведомления на http://127.0.0.1:9199/notify с send_resolved: true.

| Этап | UTC | Наблюдение |
|---|---|---|
| Исходная проверка | 07:22:35 | system=1, application=1, API=1 |
| Остановка exporter | 07:22:36 | Остановлен только учебный процесс |
| Pending | 07:22:48 | Оба job в pending |
| Firing | 07:23:18 | LabScrapeUnavailable по двум job |
| Уведомление firing | 07:23:22 | Две строки в journal receiver |
| Возобновление exporter | 07:23:23 | Исходный URL и CA |
| Восстановление up | 07:23:37 | Оба job=1, API=1 |
| Resolved | 07:23:37, 07:23:52 | Сообщения получены для двух экземпляров |
| Inactive | 07:23:48 | Оба правила inactive |

От остановки до firing по наблюдению прошло 42.5 с, до уведомления 46.4 с. От запуска до первого resolved 14.2 с, до второго 29.2 с, полный интервал 76.4 с. Время зависит от фазы scrape/evaluation и группировки. При остановке обе цели up=0, запрос lab_api_probe_success вернул пустую серию. Обнаружена недоступность сборщика, состояние API по отсутствующему значению неизвестно. После запуска Grafana показывает новые значения и обе UP.

- [Pending](../../evidence/labs56-57/56-pending.png)
- [Firing](../../evidence/labs56-57/56-firing.png)
- [Alertmanager](../../evidence/labs56-57/56-alertmanager.png)
- [Журнал receiver](../../evidence/labs56-57/56-receiver.png)
- [Inactive](../../evidence/labs56-57/56-inactive.png)
- [Grafana после восстановления](../../evidence/labs56-57/56-grafana-restored.png)
- [Фактический протокол](../../evidence/labs56-57/alerts56.json)

Второе правило проверено синтаксически. Для отдельной функциональной проверки по согласованию временно запустить exporter с заведомо отсутствующим путём на том же HTTPS-хосте и CA. При HTTP 404, up=1 и lab_api_probe_success=0 дождаться for, затем вернуть /status, проверить resolved. В данном прогоне сценарий 404 оставлен на согласование.

СРСП: учебное правило `100*lab_memory_used_ratio > 80` с for: 2m, severity warning. Две минуты фильтруют краткие колебания. Без нагрузки выполнить promtool test rules с искусственной последовательностью 70%, затем 85% на отдельной фикстуре и проверить ожидаемое срабатывание после 2m.

Контур мониторинга восстановлен, исходные данные в томах сохранены. Получатели только локальные.
