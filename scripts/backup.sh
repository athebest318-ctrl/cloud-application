#!/usr/bin/env bash
set -Eeuo pipefail
umask 077
SOURCE_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
PROJECT_DIR="${CLOUDAPP_DEPLOY_DIR:-$SOURCE_DIR}"
cd "$PROJECT_DIR"
BACKUP_DIR="${CLOUDAPP_BACKUP_DIR:-$PROJECT_DIR/backups}"
mkdir -p "$BACKUP_DIR"
chmod 700 "$BACKUP_DIR"
BACKUP_DIR="$(cd "$BACKUP_DIR" && pwd)"
DB_USER=$(docker compose exec -T db printenv POSTGRES_USER)
DB_NAME=$(docker compose exec -T db printenv POSTGRES_DB)
TEMP_FILE=$(mktemp "$BACKUP_DIR/cloudapp_$(date -u +%Y%m%d_%H%M%S)_XXXXXX.dump.tmp")
BACKUP_FILE="${TEMP_FILE%.tmp}"
trap 'rm -f -- "$TEMP_FILE" "${TEMP_FILE}.sha256"' EXIT
docker compose exec -T db pg_dump -U "$DB_USER" -d "$DB_NAME" -Fc > "$TEMP_FILE"
test -s "$TEMP_FILE"
docker compose exec -T db pg_restore --list < "$TEMP_FILE" > /dev/null
mv -- "$TEMP_FILE" "$BACKUP_FILE"
(cd "$BACKUP_DIR" && sha256sum "$(basename "$BACKUP_FILE")") > "${TEMP_FILE}.sha256"
mv -- "${TEMP_FILE}.sha256" "${BACKUP_FILE}.sha256"
echo "Backup completed successfully"
echo "File: $BACKUP_FILE"
