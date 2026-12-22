# Cloud Application

Учебное REST API для управления облачными сервисами и файлами. Данные хранятся в PostgreSQL, права доступа определяются ролями, пароли хранятся как Argon2-хеши. В проекте реализованы учебные задания по ЛР 1–29; наличие кода не заменяет проверки и отчёты по каждой работе.

## Быстрый локальный запуск (Windows / WSL)

Скачайте полный ZIP репозитория и распакуйте его. При установленном Docker Desktop запустите `Start.cmd` двойным щелчком. Скрипт использует отдельный Compose-проект, создаёт случайные секреты, собирает образ, запускает PostgreSQL, миграции и приложение, проверяет HTTP и чтение БД. Swagger: http://127.0.0.1:8080/docs. Остановка без удаления томов: `Stop.cmd`. В WSL/Linux: `bash start.sh`; остановка `bash start.sh --stop`. Подробнее: [LOCAL_START.md](LOCAL_START.md).

## Docker Compose и уведомления ЛР 29

На этом компьютере готовая папка проекта уже содержит локальные `.env` и `secrets/`. Запустите Docker Desktop, затем в PowerShell из этой папки:

```powershell
docker build -t cloud-application:0.2 .
docker compose up -d
docker compose ps
```

Откройте http://127.0.0.1:8080/docs. Если команда `docker` не найдена, откройте новое окно PowerShell либо выполните `$env:PATH = "$env:LOCALAPPDATA\Programs\DockerDesktop\resources\bin;$env:PATH"`. PostgreSQL и файлы объектов находятся в отдельных Docker volumes. `docker compose down` останавливает систему и сохраняет данные; не добавляйте `-v`, если данные нужны. База контейнера отдельная от локальной базы pgAdmin.

Для новой копии проекта перед запуском создайте настройки и секреты: `Copy-Item .env.example .env`, `New-Item -ItemType Directory -Force secrets`, затем `python -c "import secrets; from pathlib import Path; p=Path('secrets'); (p/'lab_db_password').write_text(secrets.token_urlsafe(24)); (p/'auth_secret').write_text(secrets.token_urlsafe(32))"`. Сохраните эти секреты: пароль PostgreSQL используется при первом создании volume и не меняется автоматически при изменении файла. Не публикуйте `.env` и `secrets/`.

### Как показать уведомления

1. В Swagger раскройте `POST /auth/login`, нажмите **Try it out**, введите логин и пароль пользователя с ролью operator или administrator и нажмите **Execute**. В текущей учебной базе подготовлены `lab29_operator` и `lab29_viewer` с паролем `CloudLab29!` (только учебная база на этом компьютере). Для новой базы пользователи не создаются автоматически.
2. Скопируйте `access_token`, нажмите **Authorize**, вставьте токен и подтвердите.
3. В разделе **Integration** откройте `POST /integration/notifications`, **Try it out**, введите `{"recipient":"student01@cloud.local","message":"Service started"}` и нажмите **Execute**. Успех — ответ 200 и `status: accepted`.
4. Выйдите из авторизации и повторите вход как `lab29_viewer`: тот же запрос вернёт 403, так как у viewer нет права `services.write`.

Основное приложение вызывает `http://notification:9000/notifications` внутри сети Compose. Сервис уведомлений не публикует порт 9000, хранит записи только в памяти и не отправляет реальные письма. При пересоздании контейнера записи пропадают. По заданию ЛР 29 отсутствие сервиса пока не обрабатывается; это тема ЛР 30. Для диагностики: `docker compose logs --tail 30 app notification`. Проверка DNS: `docker compose exec app python -c "import socket; print(socket.gethostbyname('notification'))"`.

## Сборка образа Docker

Запустите Docker Desktop и дождитесь запуска Engine. В PowerShell из корня проекта выполните:

```powershell
docker build -t cloud-application:0.1 .
docker image ls cloud-application
docker image inspect cloud-application:0.1
docker image history cloud-application:0.1
```

Если команда `docker` не найдена после установки Docker Desktop, откройте новое окно PowerShell либо временно добавьте путь для текущего окна:

```powershell
$env:PATH = "$env:LOCALAPPDATA\Programs\DockerDesktop\resources\bin;$env:PATH"
```

Образ использует Python 3.14, непривилегированного пользователя `appuser` и метаданные порта 8000. Локальные секреты, сертификаты, настройки и данные не входят в образ. Эта работа посвящена сборке образа; для запуска контейнеру дополнительно понадобятся настройки, секреты и доступ к PostgreSQL, что рассматривается в следующей лабораторной работе. Объявление `EXPOSE` само по себе не публикует порт.

## Запуск на этом компьютере

Откройте PowerShell в папке проекта и выполните:

```powershell
.\run_windows.cmd
```

Если в `.env` установлено `HTTPS_ENABLED=true`, адрес: https://localhost:8443/docs. Локальный самоподписанный сертификат создан для обучения; браузер может попросить подтвердить исключение. Если используется доверенный `mkcert`, предупреждения не будет. При `HTTPS_ENABLED=false` адрес: http://127.0.0.1:8010/docs. Остановить сервер: `Ctrl+C`.

Сценарий демонстрации: [DEMO_GUIDE.md](DEMO_GUIDE.md). Пользователи `student01`, `student02`, `student03` имеют роли viewer, operator, administrator. Пароль учебных аккаунтов задаётся отдельно и не публикуется в Git.

## Установка на другом компьютере

1. Установите Python 3.14 и PostgreSQL, создайте базу и пользователя.
2. В папке проекта выполните:

```powershell
python -m venv .venv
.\.venv\Scripts\python.exe -m pip install -r requirements.txt
Copy-Item .env.example .env
New-Item -ItemType Directory -Force secrets
```

3. В `.env` укажите `DB_HOST`, `DB_PORT`, `DB_NAME`, `DB_USER`. Создайте файл `secrets/lab_db_password`, содержащий только пароль пользователя PostgreSQL. Создайте файл `secrets/auth_secret` со случайным значением. Например:

```powershell
.\.venv\Scripts\python.exe -c "import secrets; from pathlib import Path; Path('secrets/auth_secret').write_text(secrets.token_urlsafe(32), encoding='utf-8')"
```

4. Подготовьте базу и запустите приложение:

```powershell
.\.venv\Scripts\python.exe -m alembic upgrade head
.\.venv\Scripts\python.exe -m scripts.init_access
.\run_windows.cmd
```

Окружение PowerShell активировать не требуется. `.env`, `secrets/`, локальные сертификаты и файлы хранилища не входят в Git и архив проекта. Для HTTPS создайте сертификат `certs/localhost.pem` и ключ `certs/localhost-key.pem` с помощью `mkcert`, затем включите `HTTPS_ENABLED=true`. Без сертификата оставьте `false`.

## Проверка

```powershell
.\.venv\Scripts\python.exe -m pytest -q
.\.venv\Scripts\python.exe -m pip check
.\.venv\Scripts\python.exe -m alembic current
.\.venv\Scripts\python.exe -m scripts.check_secret_config
```

Ожидаемая миграция: `008_password_hash (head)`. Отмена этой миграции не восстанавливает исходные пароли: хеширование необратимо.

## Ошибки запуска

Если PowerShell запрещает `Activate.ps1`, используйте команды выше без активации. При `WinError 10013` или занятом порте измените `APP_PORT` либо `HTTPS_PORT` в `.env` или запустите `run_windows.cmd 8020`. При ошибке подключения к PostgreSQL проверьте сервер, имя БД и файл `secrets/lab_db_password`. При отсутствии сертификата создайте его или временно переключите `HTTPS_ENABLED=false`.

## Эксплуатационные работы 36 37 и 39

Сценарии установки и проверки: [deploy](deploy/README.md). Отдельные отчёты Word на имя Дьяченко Артема находятся в [reports/labs_36_39](reports); тексты для просмотра на GitHub: [ЛР 36](docs/reports/lr36.md), [ЛР 37](docs/reports/lr37.md), [ЛР 39](docs/reports/lr39.md). Протоколы реальных проверок находятся в [evidence/labs_36_39](evidence/labs_36_39).

На этом компьютере подготовлен дистрибутив WSL 2 `CloudLabs`. В нём сохранены systemd-приложение на `127.0.0.1:8000`, одиночный контейнер на `127.0.0.1:8081` и Compose-проект `cloudapp-lr38` на сетевом IP Linux, порт `8080`. Для входа используйте `wsl -d CloudLabs -u root`. После полного перезапуска WSL проверьте `ip -br addr`: при изменении адреса выполните `sh /mnt/c/Users/Артист/Documents/Codex/2026-10-31/ds/work/cloud-application/deploy/lr39-bind.sh network`. Эта команда пересоздаёт только app и не удаляет данные.

Топология ЛР 39 адаптирована к WSL 2 NAT и vEthernet; отдельные NAT и Host-only адаптеры VirtualBox на этом компьютере не создавались. На обычной VM передайте реальный интерфейс вторым аргументом `lr39-bind.sh`, например `network enp0s8`. По умолчанию Compose публикует app только на loopback, db и notification не публикуются.
