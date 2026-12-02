# ЛР 40–42: сеть, резервные копии, HTTPS

Рабочий стенд: отдельная Ubuntu WSL 2 `CloudLabs`, systemd, собственный
Docker Engine и Compose-проект `cloudapp-lr38`. Docker Desktop Windows
восстановлен отдельно и использует другой daemon. Образы и тома этих сред
не смешиваются. Вместо VirtualBox Host-only используется виртуальная NAT-сеть
WSL: Linux `eth0=172.30.86.85/20`, Windows `172.30.80.1`.

## ЛР 40

Перед установкой определите реальные адреса через `ip -4 addr`, `ip route`
и Windows `Test-NetConnection`. Пример не является конфигурацией для любой сети.

```sh
sudo install -m 644 deploy/network-policy.env.example /etc/cloud-application/network-policy.env
# Исправьте LAB_IF, VM_LAB_IP, CLIENT_IP и APP_HOST_PORT.
sudo install -m 755 deploy/cloudapp-lr40-network-policy.sh /usr/local/sbin/
sudo install -m 644 deploy/cloudapp-network-policy.service /etc/systemd/system/
sudo systemctl daemon-reload
sudo systemctl enable --now cloudapp-network-policy.service
sudo iptables -L CLOUDAPP-LR40 -n -v --line-numbers
```

Скрипт требует iptables backend с DOCKER-USER. Он ограничивает только
исходный адрес/порт 8080 на eth0, не создаёт общего запрета сервера.
Повторный apply не дублирует jump. Временное отключение:
`systemctl stop cloudapp-network-policy`; включение: `systemctl start ...`.
После изменения IP остановите unit со старой конфигурацией, исправьте env
и снова запустите unit, чтобы удалить прежний jump.

## ЛР 41

Из корня рабочего проекта: `bash scripts/backup.sh`. Если рабочий Compose
расположен отдельно: `CLOUDAPP_DEPLOY_DIR=/opt/cloud-application/deploy bash scripts/backup.sh`.
Дополнительно поддерживается `CLOUDAPP_BACKUP_DIR`. Архив Custom и SHA-256
создаются с правами 0600 в каталоге 0700. Имена уникальны даже при
одновременном запуске. Проверяются размер и читаемость архива.
После согласования с ЛР 44 каталог по умолчанию — `$HOME/cloud-application/backups`;
также сохранён параметр `BACKUP_DIR`. Для каталога из протоколов ЛР 41
задайте `CLOUDAPP_BACKUP_DIR=/opt/cloud-application/deploy/backups`.

```sh
cd /opt/cloud-application/deploy/backups
sha256sum -c ARCHIVE.dump.sha256
cd ..
docker compose exec -T db createdb -U postgres UNIQUE_TEST_DATABASE
docker compose exec -T db pg_restore -U postgres -d UNIQUE_TEST_DATABASE \
  --no-owner --exit-on-error --single-transaction < backups/ARCHIVE.dump
```

Указывайте только отдельную тестовую базу, отличающуюся от основной.
`--clean --if-exists` разрешён для повторного восстановления в эту тестовую базу.
Архивы и содержимое прикладных таблиц не публикуются в Git. На стенде сохранены
две копии и три базы `cloudapp_restore*_lr41_20261128`.
Локальный диск не обеспечивает правило 3–2–1: для эксплуатации необходимы
независимое хранилище, регламент, срок хранения и регулярное пробное восстановление.

## ЛР 42

См. [nginx/README.md](nginx/README.md). Итоговая публикация app —
`127.0.0.1:8080`; Nginx принимает 80/443. Политика ЛР40 остаётся включённой
для прежнего внешнего маршрута, но не ограничивает новые host-порты Nginx.
Домен cloudapp.test сопоставляется адресу Linux на уровне тестового клиента
через curl `--resolve`; системный hosts и Root Windows не изменялись.
Закрытые ключи и материалы локального CA хранятся только в Linux.

Протоколы: `evidence/labs_40_42/`. Word и текстовые отчёты:
`reports/labs_40_42/` и `docs/reports/lr40.md` — `lr42.md`.
