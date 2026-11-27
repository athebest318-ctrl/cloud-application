# HTTPS для Cloud Application
Стенд использует Ubuntu, Nginx, OpenSSL и рабочую систему Docker Compose в /opt/cloud-application/deploy. В .env должен быть параметр APP_PUBLISH_IP, используемый в публикации порта app. До установки проверьте доступность базы и приложения.
1. Установите nginx, openssl и curl. В hosts клиента добавьте 192.168.56.10 cloudapp.test с фактическим IP виртуальной машины.
2. Выполните sudo bash deploy/nginx/setup-lr42.sh из корня репозитория. Скрипт переводит публикацию app на 127.0.0.1:8080, включает прокси и создаёт локальный CA и сертификат cloudapp.test. Для нового стенда ключи генерируются заново.
3. Рабочий сайт расположен в /etc/nginx/sites-available/cloudapp. HTTP 80 перенаправляет на HTTPS 443. После правок выполните sudo nginx -t и sudo systemctl reload nginx.
4. Скопируйте на клиент только /home/student/cloudapp-lab-ca.crt. Проверьте curl --cacert cloudapp-lab-ca.crt https://cloudapp.test/status. Для Windows Schannel без службы проверки отзыва учебного CA добавьте --ssl-revoke-best-effort.
5. Для проверки срока выполните sudo bash deploy/nginx/check-cert.sh. Закрытые ключи остаются на VM, доступ к ним имеет root.
