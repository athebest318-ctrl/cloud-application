#!/usr/bin/env bash
# Cloud Application local launcher for WSL / Linux. Does not require sudo
# when Docker is already accessible to the current user.
set -euo pipefail
cd -- "$(dirname -- "${BASH_SOURCE[0]}")"
project=cloudapp-local
port=''
skip_build=false
stop=false
create_admin=false
while (($#)); do
  case "$1" in
    --project) project="${2:?specify a project name}"; shift ;;
    --port) port="${2:?specify a port}"; shift ;;
    --skip-build) skip_build=true ;;
    --stop) stop=true ;;
    --create-admin) create_admin=true ;;
    --help|-h)
      printf '%s\n' 'Usage: bash start.sh [--port 8080] [--project cloudapp-local] [--skip-build] [--stop] [--create-admin]'
      exit 0 ;;
    *) echo "Unknown option: $1" >&2; exit 2 ;;
  esac
  shift
done
[[ "$project" =~ ^[a-z0-9][a-z0-9_-]*$ ]] || { echo 'Invalid Compose project name.' >&2; exit 2; }
command -v docker >/dev/null || { echo 'Docker CLI unavailable. Start Docker Desktop/WSL integration or your local Docker Engine.' >&2; exit 1; }
[[ -f compose.yaml && -f .env.example ]] || { echo 'Extract the complete repository first.' >&2; exit 1; }
docker info >/dev/null 2>&1 || { echo 'Docker engine unavailable. Check Docker Desktop / WSL integration or local engine permissions.' >&2; exit 1; }
if [[ -n "${DOCKER_CONTEXT:-}" || -z "${DOCKER_HOST:-}" ]]; then
  endpoint="$(docker context inspect --format '{{.Endpoints.docker.Host}}')"
else
  endpoint="$DOCKER_HOST"
fi
case "$endpoint" in
  unix://*|npipe:////./pipe/*) ;;
  *) echo 'Refusing non-local Docker endpoint; use your local Docker context.' >&2; exit 1 ;;
esac
[[ "$(docker info --format '{{.OSType}}')" == linux ]] || { echo 'Switch Docker to Linux containers.' >&2; exit 1; }
docker compose version
local_dir=".local-run/$project"
env_file="$local_dir/.env"
secret_dir="$local_dir/secrets"
if [[ -z "$port" ]]; then
  port=8080
  if [[ -f "$local_dir/port.txt" ]]; then port="$(cat "$local_dir/port.txt")"; fi
fi
[[ "$port" =~ ^[1-9][0-9]{0,4}$ ]] && ((10#$port <= 65535)) || { echo 'Port must be 1-65535.' >&2; exit 2; }
export CLOUD_APP_IMAGE="cloud-application:local-$project"
export CLOUD_ENV_FILE="$env_file"
export CLOUD_SECRETS_DIR="$secret_dir"
export APP_PUBLISH_IP=127.0.0.1
export APP_PUBLISH_PORT="$port"
dc=(docker compose -p "$project" --env-file "$env_file" -f compose.yaml)
if "$stop"; then
  [[ -f "$env_file" ]] || { echo 'Local project is not initialized in this folder.' >&2; exit 1; }
  "${dc[@]}" stop
  echo 'Stopped. Database and object volumes preserved.'
  exit 0
fi
if docker volume inspect "${project}_postgres_data" >/dev/null 2>&1; then
  if [[ ! -f "$secret_dir/lab_db_password" || ! -f "$secret_dir/auth_secret" ]]; then
    echo 'Existing database volume but missing secrets. Use the original folder or choose another --project. No data modified.' >&2
    exit 1
  fi
fi
umask 077
mkdir -p "$secret_dir"
chmod 700 "$local_dir" "$secret_dir"
[[ -f "$env_file" ]] || cp .env.example "$env_file"
for name in lab_db_password auth_secret; do
  file="$secret_dir/$name"
  if [[ ! -e "$file" ]]; then
    # Directory is private; read permission on the mounted file is needed
    # by the image's non-root appuser, even when host UID differs.
    (set -o noclobber; od -An -N32 -tx1 /dev/urandom | tr -d ' \n' > "$file")
    chmod 644 "$file"
  fi
  [[ -s "$file" ]] || { echo "Empty secret: $file; restore it, do not regenerate it." >&2; exit 1; }
done

echo '[1/4] Checking Compose configuration'
"${dc[@]}" config --quiet
echo '[2/4] Preparing images (first run needs internet)'
if ! "$skip_build" || ! docker image inspect "$CLOUD_APP_IMAGE" >/dev/null 2>&1; then
  docker build -t "$CLOUD_APP_IMAGE" .
fi
if ! docker image inspect postgres:18 >/dev/null 2>&1; then docker pull postgres:18; fi
echo '[3/4] Starting PostgreSQL, migrations, app and notification'
if ! "${dc[@]}" up -d --no-build --pull never; then
  "${dc[@]}" ps -a || true
  echo "Startup failed. If port $port is occupied, retry with --port 8085." >&2
  exit 1
fi
printf '%s' "$port" > "$local_dir/port.txt"
echo '[4/4] Waiting for HTTP and database readiness'
base="http://127.0.0.1:$port"
command -v curl >/dev/null || { echo "curl unavailable; open $base/docs for manual verification." >&2; exit 1; }
ready=false
for ((i=0;i<60;i++)); do
  if status="$(curl -fsS --max-time 3 "$base/status" 2>/dev/null)" &&
     count="$(curl -fsS --max-time 3 "$base/service-count" 2>/dev/null)" &&
     grep -Eq '"status"[[:space:]]*:[[:space:]]*"ok"' <<<"$status" &&
     grep -Eq '"services"[[:space:]]*:[[:space:]]*[0-9]+' <<<"$count"; then
    ready=true
    break
  fi
  sleep 2
done
"${dc[@]}" ps -a
if ! "$ready"; then
  echo "Readiness check failed. Check logs: docker logs --tail 30 ${project}-app-1 and ${project}-migrate-1." >&2
  exit 1
fi
printf '\nCloud Application is ready: %s/docs\nStatus: %s/status\nDatabase: %s\n' "$base" "$base" "$count"
if "$create_admin"; then "${dc[@]}" exec app python -m app.local_admin; fi
