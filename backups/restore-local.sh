#!/usr/bin/env bash
set -euo pipefail
umask 077

BACKUP_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT_DIR="$(dirname "$BACKUP_DIR")"
STATE_DIR="$ROOT_DIR/university_backend/.tmp"
POSTGRES_ENV_FILE="${SIT_POSTGRES_ENV_FILE:-$HOME/.local/share/sit-development/postgres/local.env}"
dump="${1:-$BACKUP_DIR/database/aiven-defaultdb-20261201-110539.dump}"
seaweed="${2:-$BACKUP_DIR/files_data/seaweedfs-20261201-120443.tar.gz}"
uploads="${3:-$BACKUP_DIR/files_data/local-uploads-20261201-120443.tar.gz}"

if (( $# != 0 && $# != 3 )); then
  printf 'Usage: %s [database.dump seaweedfs.tar.gz local-uploads.tar.gz]\n' "$0" >&2
  exit 1
fi
dump=$(realpath "$dump")
seaweed=$(realpath "$seaweed")
uploads=$(realpath "$uploads")
for file in "$dump" "$seaweed" "$uploads" "$POSTGRES_ENV_FILE"; do test -r "$file"; done

docker_host="${DOCKER_HOST:-$(docker context inspect --format '{{.Endpoints.docker.Host}}')}"
[[ "$docker_host" == unix://* ]] || { printf 'Select the local Docker socket before restoring.\n' >&2; exit 1; }
docker info --format '{{.ServerVersion}}' >/dev/null
mkdir -p "$STATE_DIR"
exec 8>"$STATE_DIR/dev.lock"
flock -n 8 || { printf 'Stop the development apps and wait for any backup to finish before restoring.\n' >&2; exit 1; }
listener=$(ss -Hlt '( sport = :5000 )')
[[ -z "$listener" ]] || { printf 'Stop the backend before restoring.\n' >&2; exit 1; }

compose=(docker compose --env-file "$POSTGRES_ENV_FILE"
  -f "$ROOT_DIR/postgres-compose.yml" -f "$ROOT_DIR/compose.dev.yml")

printf '[  0%%] Checking backup files\n'
(cd "$(dirname "$dump")" && sha256sum -c "$(basename "$dump").sha256")
seaweed_name=$(basename "$seaweed")
if [[ -f "$seaweed.sha256" ]]; then
  (cd "$(dirname "$seaweed")" && sha256sum -c "$seaweed_name.sha256")
else
  stamp="${seaweed_name#seaweedfs-}"
  stamp="${stamp%.tar.gz}"
  (cd "$(dirname "$seaweed")" && sha256sum -c "files-$stamp.sha256")
fi
tar -tzf "$uploads" >/dev/null

printf '[ 15%%] Starting PostgreSQL and checking its contents\n'
"${compose[@]}" up -d --no-recreate --wait --wait-timeout 90 postgres
psql=("${compose[@]}" exec -T postgres psql -XAt -v ON_ERROR_STOP=1 -U sit_local -d sit_local)
tables=$("${psql[@]}" -c "SELECT count(*) FROM pg_tables WHERE schemaname='public';")
if [[ "$tables" != 0 ]]; then
  printf 'Restore stopped. The local PostgreSQL database already has %s public tables.\n' "$tables" >&2
  exit 1
fi

printf '[ 30%%] Preparing an empty SeaweedFS volume\n'
volume=$("${compose[@]}" config --format json | node -p \
  'JSON.parse(require("node:fs").readFileSync(0, "utf8")).volumes.seaweedfs_data.name')
if docker volume inspect "$volume" >/dev/null 2>&1; then
  volume="sit-restored-seaweedfs-$(date -u +%Y%m%d-%H%M%S)-$$"
fi
export SIT_SEAWEEDFS_VOLUME="$volume"
old_storage=$("${compose[@]}" ps --status running -q seaweedfs)
if [[ -n "$old_storage" ]]; then "${compose[@]}" stop -t 60 seaweedfs; fi
"${compose[@]}" create seaweedfs

printf '[ 40%%] Importing SeaweedFS files into %s\n' "$volume"
docker run --rm -i --mount "type=volume,src=$volume,dst=/data" alpine:3 \
  sh -ec 'test -z "$(find /data -mindepth 1 ! -path /data/filerldb2 -print -quit)" || {
      echo "SeaweedFS restore target already contains data." >&2; exit 1;
    }; tar -xzf - -C /data; test -d /data/filerldb2
    if [ -d /data/m9333 ]; then
      previous_master=$(mktemp -d /data/previous-master-XXXXXX)
      mv /data/m9333 "$previous_master/"
    fi' < "$seaweed"

printf '[ 70%%] Restoring local uploads and saving the active SeaweedFS volume\n'
tar -xzf "$uploads" --skip-old-files -C "$ROOT_DIR/university_backend"

python3 - "$POSTGRES_ENV_FILE" "$volume" <<'PY'
from pathlib import Path
import os
import re
import sys
import tempfile

path = Path(sys.argv[1]).resolve()
volume = sys.argv[2]
content = re.sub(r"(?m)^\s*SIT_SEAWEEDFS_VOLUME=.*(?:\n|$)", "", path.read_text())
with tempfile.NamedTemporaryFile(mode="w", dir=path.parent, delete=False) as target:
    target.write(content.rstrip("\n") + "\nSIT_SEAWEEDFS_VOLUME=" + volume + "\n")
os.replace(target.name, path)
PY

printf '[ 85%%] Restoring PostgreSQL\n'
"${compose[@]}" exec -T postgres pg_restore -U sit_local -d sit_local \
  --no-owner --no-privileges --single-transaction --exit-on-error < "$dump"
"${psql[@]}" < "$BACKUP_DIR/rewrite-local-media.sql"
tables=$("${psql[@]}" -c "SELECT count(*) FROM pg_tables WHERE schemaname='public';")
printf '[100%%] Restore complete. PostgreSQL has %s public tables.\n' "$tables"
printf 'Run ./dev-scripts/start-dev.sh from the project root to start the apps.\n'
