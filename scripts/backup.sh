#!/usr/bin/env bash
set -Eeuo pipefail
umask 077

# Определение каталога проекта
SOURCE_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
PROJECT_DIR="${CLOUDAPP_DEPLOY_DIR:-$SOURCE_DIR}"
cd "$PROJECT_DIR"

# BACKUP_DIR и его значение по умолчанию сохранены для ЛР44.
BACKUP_DIR="${CLOUDAPP_BACKUP_DIR:-${BACKUP_DIR:-$HOME/cloud-application/backups}}"

mkdir -p "$BACKUP_DIR"
chmod 700 "$BACKUP_DIR"
BACKUP_DIR="$(cd "$BACKUP_DIR" && pwd)"

# Проверка Docker Compose
docker compose version > /dev/null

DB_CONTAINER=$(docker compose ps -q db)

if [[ -z "$DB_CONTAINER" ]]; then
    echo "PostgreSQL container not found" >&2
    exit 1
fi

# Получение параметров PostgreSQL
DB_USER=$(docker compose exec -T db printenv POSTGRES_USER)

DB_NAME=$(docker compose exec -T db sh -c \
    'printf "%s" "${POSTGRES_DB:-$POSTGRES_USER}"')

: "${DB_USER:?Database user is not configured}"
: "${DB_NAME:?Database name is not configured}"

# Проверка доступности базы
docker compose exec -T db pg_isready \
    -U "$DB_USER" \
    -d "$DB_NAME" > /dev/null

# Формирование уникального имени
DATE=$(date -u +%Y%m%dT%H%M%SZ)

TEMP_FILE=$(mktemp "$BACKUP_DIR/.cloudapp_${DATE}_XXXXXX")

BACKUP_NAME=$(basename "$TEMP_FILE")
BACKUP_FILE="$BACKUP_DIR/${BACKUP_NAME#.}.dump"

trap 'rm -f -- "$TEMP_FILE" "${TEMP_FILE}.sha256"' EXIT

echo "Starting Cloud Application backup"
echo "Database: $DB_NAME"
echo "Time: $(date --iso-8601=seconds)"

# Создание резервной копии
docker compose exec -T db pg_dump \
    -U "$DB_USER" \
    -d "$DB_NAME" \
    -Fc > "$TEMP_FILE"

# Проверка размера архива
if [[ ! -s "$TEMP_FILE" ]]; then
    echo "Backup file is empty" >&2
    exit 1
fi

# Проверка читаемости архива до публикации готового файла
docker compose exec -T db pg_restore --list < "$TEMP_FILE" > /dev/null

# Сохранение архива и контрольной суммы
mv -- "$TEMP_FILE" "$BACKUP_FILE"
(cd "$BACKUP_DIR" && sha256sum "$(basename "$BACKUP_FILE")") > "${TEMP_FILE}.sha256"
mv -- "${TEMP_FILE}.sha256" "${BACKUP_FILE}.sha256"

echo "Backup completed successfully"
echo "Backup file: $BACKUP_FILE"
echo "File: $BACKUP_FILE"
echo "Backup size: $(du -h "$BACKUP_FILE" | cut -f 1)"
echo "Finished: $(date --iso-8601=seconds)"
