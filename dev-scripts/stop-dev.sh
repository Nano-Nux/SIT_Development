#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
STATE_DIR="$ROOT_DIR/university_backend/.tmp"
POSTGRES_ENV_FILE="${SIT_POSTGRES_ENV_FILE:-$HOME/.local/share/sit-development/postgres/local.env}"
. "$ROOT_DIR/scripts/process-state.sh"

if [[ -s "$STATE_DIR/dev.pid" ]]; then
  read -r pid started < "$STATE_DIR/dev.pid"
  stop_tracked_process "$pid" "$started"
fi

mkdir -p "$STATE_DIR"
exec 8>"$STATE_DIR/dev.lock"
if ! flock -n 8; then
  printf 'A development launch or backup is still active. Wait for it to finish before stopping Docker services.\n' >&2
  exit 1
fi

if command -v ss >/dev/null && [[ -n "$(ss -Hlt '( sport = :3000 or sport = :5000 )')" ]]; then
  printf 'An app port is still in use. Stop the app in its original terminal before stopping Docker services.\n' >&2
  exit 1
fi

docker info --format '{{.ServerVersion}}' >/dev/null
docker compose --env-file "$POSTGRES_ENV_FILE" \
  -f "$ROOT_DIR/postgres-compose.yml" -f "$ROOT_DIR/compose.dev.yml" stop
printf 'Development apps and Docker services stopped. Data volumes preserved.\n'
