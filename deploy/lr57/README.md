# Изолированная копия для ЛР 57–58

Выполнять на выделенном CloudLabs. Комплект использует корневой compose.yaml из репозитория и имеющийся проверенный образ cloud-application:lr37-stable. Отдельное имя проекта cloudapp-lr57 создаёт собственную сеть и тома postgres_data и object_data.

При первичной подготовке создать /root/cloudapp-lr57, скопировать в него compose.yaml, каталог docker/postgres, данный nginx.conf и .env.example как .env. В каталоге secrets создать новые независимые lab_db_password и auth_secret, не копируя секреты исходного стенда. Файлы должны быть доступны UID/GID 1000 образа app, права 640. Для .env установить 600. CA и TLS-сертификат используются локально из учебного стенда.

```sh
cd /root/cloudapp-lr57
dc() { docker compose -p cloudapp-lr57 -f compose.yaml "$@"; }
dc config --quiet
dc config --services
dc up -d --no-build --pull never
nginx -t -p /root/cloudapp-lr57/ -c /root/cloudapp-lr57/nginx.conf
nginx -p /root/cloudapp-lr57/ -c /root/cloudapp-lr57/nginx.conf
```

Nginx имеет отдельный PID-файл и локальные порты 8057 (HTTP для Swagger) и 8457 (HTTPS). Upstream — app на 8157. Проверяем HTTPS с CA и именем cloudapp.test, направляя запрос на 127.0.0.1:8457:

```sh
curl --resolve cloudapp.test:8457:127.0.0.1 --cacert /root/monitor54-56/cloudapp-lab-ca.crt --max-time 5 -i https://cloudapp.test:8457/status
```

По завершении ЛР57 app этого проекта остановлен, db и notification работают. При повторном запуске WSL проверить PID и порты отдельного Nginx, при необходимости запустить только этот экземпляр с указанным конфигом. Диагностика и предлагаемое восстановление описаны в docs/testing/incident57.md.
