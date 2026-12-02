# ЛР 44 — Резервное копирование PostgreSQL

## Назначение

Сценарий backup.sh предназначен для автоматического
логического резервного копирования базы Cloud Application.

## Рабочее окружение

- Windows 11
- Ubuntu WSL2
- Docker Desktop
- Docker Compose
- PostgreSQL 18.7
- Bash

## Параметры базы данных

- Сервис: db
- База данных: cloud_application
- Пользователь: postgres
- Docker Volume: postgres_data

## Запуск резервного копирования

Из корневого каталога проекта:

    bash scripts/backup.sh

Архивы создаются в формате PostgreSQL Custom.
Каждый архив получает уникальное имя.

## Каталог хранения

    $HOME/cloud-application/backups

Каталог имеет права 700, файлы — 600.

Совместимость с ЛР 41: `CLOUDAPP_DEPLOY_DIR` задаёт каталог рабочего Compose,
`CLOUDAPP_BACKUP_DIR` — каталог архивов и имеет приоритет над `BACKUP_DIR`.
Без этих параметров сохраняется приведённый выше каталог ЛР 44.
Архив проверяется через `pg_restore --list`; рядом сохраняется SHA-256:

    cd /path/to/backups
    sha256sum -c cloudapp_....dump.sha256

Для отдельного стенда ЛР 40–42:

    CLOUDAPP_DEPLOY_DIR=/opt/cloud-application/deploy \
      CLOUDAPP_BACKUP_DIR=/opt/cloud-application/deploy/backups \
      bash scripts/backup.sh

## Восстановление

Создать отдельную тестовую базу:

    docker compose exec -T db createdb -U postgres -T template0 cloudapp_lr44_recovery

Восстановить архив:

    docker compose exec -T db pg_restore \
        -U postgres \
        -d cloudapp_lr44_recovery \
        --no-owner \
        --no-privileges \
        --exit-on-error \
        --single-transaction \
        < /path/to/backup.dump

Вместо /path/to/backup.dump необходимо указать
фактический путь к резервной копии.

## Результаты испытаний

- Исходный размер базы: 8238 kB
- Размер базы после экспериментов: 8310 kB
- SQL-копия: 18 КБ
- Custom-копия: 27 КБ
- Копия отдельной схемы: 2,8 КБ
- Время копирования: 1,634 секунды
- Время восстановления: 0,337 секунды
- Восстановление контрольных данных: успешно

## Безопасность

Запрещается публиковать архивы базы данных,
файлы секретов и пароли в GitHub.

Резервные копии должны храниться отдельно
от постоянного тома PostgreSQL.

Восстановление необходимо выполнять в отдельных
тестовых базах данных.

Рекомендуется применять правило 3-2-1.

## Ограничения

Сценарий сохраняет базу PostgreSQL, но не файлы
объектного хранилища и не всю инфраструктуру.

HTTPS внутри WSL проверен успешно. UFW активирован. Внешний доступ к PostgreSQL по IP WSL заблокирован.
