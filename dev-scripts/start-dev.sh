#!/usr/bin/env bash

set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
STATE_DIR="$ROOT_DIR/university_backend/.tmp"
POSTGRES_ENV_FILE="${SIT_POSTGRES_ENV_FILE:-$HOME/.local/share/sit-development/postgres/local.env}"
compose=(docker compose --env-file "$POSTGRES_ENV_FILE"
  -f "$ROOT_DIR/postgres-compose.yml" -f "$ROOT_DIR/compose.dev.yml")
. "$ROOT_DIR/scripts/process-state.sh"

mkdir -p "$STATE_DIR"
exec 8>"$STATE_DIR/dev.lock"
if ! flock -n 8; then
  printf 'A development launch, stop, or backup is already active.\n' >&2
  exit 1
fi

app_pids=()
cleanup() {
  local pid
  for pid in "${app_pids[@]}"; do
    kill -TERM -- "-$pid" 2>/dev/null || true
  done
  if ((${#app_pids[@]})); then
    wait "${app_pids[@]}" 2>/dev/null || true
  fi
  rm -- "$STATE_DIR/dev.pid"
}
printf '%s %s\n' "$$" "$(process_started_at "$$")" > "$STATE_DIR/dev.pid"
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM

if ! docker info --format '{{.ServerVersion}}' >/dev/null; then
  printf 'Docker is unavailable to this shell. See %s/docs_and_guidelines/guidelines.md before starting.\n' "$ROOT_DIR" >&2
  exit 1
fi

if [[ ! -r "$POSTGRES_ENV_FILE" ]]; then
  printf 'Missing PostgreSQL settings at %s. See %s/docs_and_guidelines/guidelines.md.\n' "$POSTGRES_ENV_FILE" "$ROOT_DIR" >&2
  exit 1
fi

# Check effective backend settings before starting a process that can write to the database.
(
  cd "$ROOT_DIR/university_backend"
  node "$ROOT_DIR/scripts/check-dev-endpoints.cjs"
)

printf 'Starting PostgreSQL...\n'
"${compose[@]}" up -d --wait --wait-timeout 90 postgres
if [[ "$("${compose[@]}" exec -T postgres psql -XAt -v ON_ERROR_STOP=1 \
  -U sit_local -d sit_local -c "SELECT to_regclass('public.\"Admin\"') IS NOT NULL;")" != t ]]; then
  printf 'PostgreSQL is running, but the local SIT schema is missing. See %s/docs_and_guidelines/guidelines.md for restore steps.\n' "$ROOT_DIR" >&2
  exit 1
fi

printf 'Starting SeaweedFS and Prometheus...\n'
"${compose[@]}" up -d --wait --wait-timeout 90 seaweedfs prometheus

wait_for_http() {
  local url="$1"
  local expected="${2:-}"
  local pid="${3:-}"
  local attempt response
  for ((attempt = 0; attempt < 90; attempt++)); do
    if [[ -n "$pid" ]] && ! kill -0 "$pid" 2>/dev/null; then
      printf 'Application exited before %s became ready. Check its output above.\n' "$url" >&2
      return 1
    fi
    if response=$(curl --noproxy '*' -fsS --max-time 2 "$url" 2>/dev/null) &&
      [[ "$response" == *"$expected"* ]]; then
      return 0
    fi
    sleep 1
  done
  printf 'Service did not become ready at %s\n' "$url" >&2
  return 1
}

wait_for_http 'http://127.0.0.1:9333/cluster/status' '"IsLeader":true'
wait_for_http 'http://127.0.0.1:8333/'
wait_for_http 'http://127.0.0.1:8888/'
wait_for_http 'http://127.0.0.1:9000/-/ready'

# Give each npm process its own process group so its watcher and children stop together.
set -m

printf '%s\n' \
  'Starting NestJS and Next.js...' \
  'Frontend URL (starting): http://localhost:3000' \
  'Backend URL (starting):  http://localhost:5000/api'
(cd "$ROOT_DIR/university_backend" && PORT=5000 exec npm run start:dev) 8>&- &
app_pids+=("$!")
(cd "$ROOT_DIR/university_frontend" && exec npm run dev -- --port 3000) 8>&- &
app_pids+=("$!")

wait_for_http 'http://127.0.0.1:5000/api/departments' '' "${app_pids[0]}"
wait_for_http 'http://127.0.0.1:3000/api/metrics' '' "${app_pids[1]}"

printf '%s\n' \
  'Development stack ready.' \
  'Frontend:   http://localhost:3000' \
  'Backend:    http://localhost:5000/api' \
  'PostgreSQL: 127.0.0.1:55432' \
  'SeaweedFS:  http://127.0.0.1:8333 (S3), http://127.0.0.1:8888 (filer)' \
  'Prometheus: http://127.0.0.1:9000' \
  'Ctrl+C stops the Node.js apps. Docker services remain running.'
wait -n "${app_pids[@]}"
