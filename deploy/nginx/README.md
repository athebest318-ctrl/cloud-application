# HTTPS для Cloud Application

Nginx на Linux принимает HTTP 80 и TLS 443. Upstream — 127.0.0.1:8080,
контейнер app слушает 8000. PostgreSQL 5432 и notification 9000 не публикуются.

1. Установите `nginx openssl curl`. Проверьте работающий Compose в
   `/opt/cloud-application/deploy` и параметр `APP_PUBLISH_IP` в его `.env`.
2. Выполните `sudo bash deploy/nginx/setup-lr42.sh` из рабочего репозитория.
   При другом каталоге задайте `CLOUDAPP_DEPLOY_DIR`. Скрипт сохраняет `.env.lr42.bak`,
   переводит app на loopback, проверяет HTTP proxy, создаёт CA (365 дней) и
   серверный сертификат (90 дней), проверяет подпись и включает HTTPS.
   Повторный запуск сохраняет ключи и сертификаты; при истечении срока проверка
   останавливает установку для контролируемого перевыпуска.
3. Конфигурация: `/etc/nginx/sites-available/cloudapp`, ссылка в `sites-enabled`.
   Ключ CA: `/etc/cloud-application/pki/ca/ca.key`, ключ сервера:
   `/etc/nginx/tls/cloudapp/cloudapp.key`. Каталоги 0700, ключи 0600.
   Эти файлы не переносятся в Git. На новом стенде выпускаются новые ключи.
4. Передайте клиенту только `/root/cloudapp-lab-ca.crt`; сравните SHA-256.
   Запрос без изменения hosts и системного хранилища доверия Windows:

   ```powershell
   curl.exe --noproxy "*" --ssl-revoke-best-effort --cacert cloudapp-lab-ca.crt --resolve cloudapp.test:443:VM_IP https://cloudapp.test/status
   ```

   Замените VM_IP фактическим адресом Linux. Для редиректа добавьте
   `--resolve cloudapp.test:80:VM_IP -L` и начните с HTTP URL.
   Администратор может добавить `VM_IP cloudapp.test` в hosts.
   Импорт учебного CA в Windows Root необязателен для проверки через `--cacert`.
   Учебный CA не публикует CRL/OCSP. Schannel требует
   `--ssl-revoke-best-effort` для недоступных сведений об отзыве;
   подпись, срок и соответствие имени сертификата продолжают проверяться.
5. Проверки: `sudo nginx -t`, `sudo systemctl reload nginx`,
   `sudo bash deploy/nginx/check-cert.sh`. Журналы:
   `/var/log/nginx/cloudapp.access.log` и `cloudapp.error.log`.
   Остановка только app должна дать HTTPS 502; после `docker compose start app`
   и перехода в healthy снова ожидается 200.
6. Политика ЛР40 сохраняется для исходной внешней публикации 8080.
   После переноса на loopback этот маршрут недоступен извне; входные порты Nginx
   80/443 не попадают под правило DOCKER-USER. Ограничение доступа к Nginx
   при необходимости настраивается отдельно, в INPUT или средствами Nginx.
