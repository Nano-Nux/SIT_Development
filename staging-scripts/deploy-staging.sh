#!/bin/sh
set -eu
umask 077

PUBLIC_HOST="${1:-149.56.240.225}"
FRONTEND_PORT="${2:-3965}"
BACKEND_PORT="${3:-4118}"
ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
BACKEND_DIR="$ROOT_DIR/university_backend"
FRONTEND_DIR="$ROOT_DIR/university_frontend"
PID_FILE="$ROOT_DIR/.staging_pids"
STATE_DIR="$BACKEND_DIR/.tmp"
. "$ROOT_DIR/scripts/process-state.sh"

case "$PUBLIC_HOST" in
  ''|*[!A-Za-z0-9.-]*) printf 'Pass an IPv4 address or hostname as the first argument.\n' >&2; exit 1 ;;
esac
for port in "$FRONTEND_PORT" "$BACKEND_PORT"; do
  case "$port" in
    ''|*[!0-9]*) printf 'Ports must be numbers between 1 and 65535.\n' >&2; exit 1 ;;
  esac
  if ! [ "$port" -ge 1 ] || ! [ "$port" -le 65535 ]; then
    printf 'Ports must be between 1 and 65535.\n' >&2
    exit 1
  fi
done
if [ "$FRONTEND_PORT" -eq "$BACKEND_PORT" ]; then
  printf 'Frontend and backend must use different ports.\n' >&2
  exit 1
fi
if [ ! -r "$BACKEND_DIR/.env" ]; then
  printf 'Configure university_backend/.env for staging before deploying.\n' >&2
  exit 1
fi
BACKEND_URL="http://$PUBLIC_HOST:$BACKEND_PORT"
API_URL="$BACKEND_URL/api"

# Install the minimum required tools on an unprovisioned Alpine host.
for tool in node npm curl flock; do
  if ! command -v "$tool" >/dev/null 2>&1; then
    if ! command -v apk >/dev/null 2>&1; then
      printf 'Missing required staging tool: %s\n' "$tool" >&2
      exit 1
    fi
    apk add nodejs npm curl flock
    break
  fi
done

mkdir -p "$STATE_DIR"
exec 8>"$STATE_DIR/staging.lock"
if ! flock -n 8; then
  printf 'Another staging deployment or stop is in progress.\n' >&2
  exit 1
fi

printf 'Building staging backend...\n'
cd "$BACKEND_DIR"
npm ci --include=dev
node <<'NODE'
require('dotenv').config({ quiet: true });
let url;
try {
  url = new URL(process.env.DATABASE_URL);
} catch {
  console.error('Set a valid staging DATABASE_URL in university_backend/.env.');
  process.exit(1);
}
if (
  !['postgres:', 'postgresql:'].includes(url.protocol) ||
  url.pathname === '/sit_local' ||
  (url.port === '55432' && ['localhost', '127.0.0.1', '[::1]'].includes(url.hostname))
) {
  console.error('Configure a staging PostgreSQL database before deploying. The local development database is reserved for dev-scripts/start-dev.sh.');
  process.exit(1);
}
NODE
npx prisma generate
npm run build

backend_entry="$BACKEND_DIR/dist/src/main.js"
if [ ! -f "$backend_entry" ]; then backend_entry="$BACKEND_DIR/dist/main.js"; fi
test -f "$backend_entry" || { printf 'Missing NestJS build output.\n' >&2; exit 1; }

printf 'Building staging frontend...\n'
cd "$FRONTEND_DIR"
npm ci --include=dev
NEXT_PUBLIC_API_URL="$API_URL" NODE_OPTIONS="${STAGING_BUILD_NODE_OPTIONS:---max-old-space-size=512}" npm run build
standalone="$FRONTEND_DIR/.next/standalone"
if [ ! -f "$standalone/server.js" ]; then standalone="$standalone/university_frontend"; fi
test -f "$standalone/server.js" || { printf 'Missing Next.js standalone build output.\n' >&2; exit 1; }
mkdir -p "$standalone/.next" "$standalone/public"
cp -R "$FRONTEND_DIR/public/." "$standalone/public/"
cp -R "$FRONTEND_DIR/.next/static" "$standalone/.next/"

printf 'Synchronizing the staging database...\n'
cd "$BACKEND_DIR"
npx prisma db push --skip-generate
npx prisma db execute --file prisma/updates/20261114_chinese_translations.sql --schema prisma/schema.prisma

if command -v rc-service >/dev/null 2>&1 && [ -f /etc/init.d/docker ]; then
  rc-service docker start 2>/dev/null || true
fi
storage_compose="$ROOT_DIR/seaweedfs-staging.yml"
if [ ! -f "$storage_compose" ]; then storage_compose="$ROOT_DIR/seaweedfs-compose.yml"; fi
if command -v docker >/dev/null 2>&1 && docker info >/dev/null 2>&1; then
  docker compose -f "$storage_compose" up -d
  remaining=30
  until curl --noproxy '*' -fsS --max-time 2 http://127.0.0.1:9333/cluster/status 2>/dev/null |
    grep -Eq '"IsLeader"[[:space:]]*:[[:space:]]*true'; do
    remaining=$((remaining - 1))
    if [ "$remaining" -eq 0 ]; then
      printf 'SeaweedFS master did not become ready. Check the staging Compose logs.\n' >&2
      exit 1
    fi
    sleep 1
  done
else
  printf 'Docker unavailable. The backend will use its local uploads fallback.\n'
fi

stop_staging_apps
node - "$FRONTEND_PORT" "$BACKEND_PORT" <<'NODE'
const net = require('node:net');
for (const port of process.argv.slice(2)) {
  const server = net.createServer();
  server.on('error', () => {
    console.error(`Staging port ${port} is unavailable. Check the process that owns it.`);
    process.exitCode = 1;
  });
  server.listen(Number(port), '0.0.0.0', () => server.close());
}
NODE

backend_pid=
frontend_pid=
backend_start=
frontend_start=
cleanup_failed_launch() {
  result=$?
  if [ "$result" -ne 0 ]; then
    if [ -f "$PID_FILE" ]; then
      stop_staging_apps || true
    else
      stop_tracked_process "$backend_pid" "$backend_start" || true
      stop_tracked_process "$frontend_pid" "$frontend_start" || true
    fi
    printf 'Staging startup failed. See backend_staging.log and frontend_staging.log.\n' >&2
  fi
}
trap cleanup_failed_launch EXIT
trap 'exit 130' INT
trap 'exit 143' TERM

printf 'Starting staging apps and checking readiness...\n'
cd "$BACKEND_DIR"
PORT="$BACKEND_PORT" BACKEND_PUBLIC_URL="$BACKEND_URL" S3_PUBLIC_URL="$BACKEND_URL/uploads" \
  NODE_ENV=production NODE_OPTIONS="${STAGING_NODE_OPTIONS:---max-old-space-size=128}" \
  nohup node "$backend_entry" > "$ROOT_DIR/backend_staging.log" 2>&1 < /dev/null 8>&- &
backend_pid=$!
backend_start=$(process_started_at "$backend_pid")

cd "$FRONTEND_DIR"
PORT="$FRONTEND_PORT" HOSTNAME=0.0.0.0 NEXT_PUBLIC_API_URL="$API_URL" \
  NODE_ENV=production NODE_OPTIONS="${STAGING_NODE_OPTIONS:---max-old-space-size=128}" \
  nohup node "$standalone/server.js" > "$ROOT_DIR/frontend_staging.log" 2>&1 < /dev/null 8>&- &
frontend_pid=$!
frontend_start=$(process_started_at "$frontend_pid")

# Publish the identity of these exact processes for the next stop or deploy.
printf 'BACKEND_PID=%s\nBACKEND_START=%s\nFRONTEND_PID=%s\nFRONTEND_START=%s\n' \
  "$backend_pid" "$backend_start" "$frontend_pid" "$frontend_start" > "$STATE_DIR/staging.pids.next"
mv "$STATE_DIR/staging.pids.next" "$PID_FILE"

wait_for_app() {
  url=$1
  app_pid=$2
  app_start=$3
  remaining=60
  while [ "$remaining" -gt 0 ]; do
    same_process "$app_pid" "$app_start" || break
    if curl --noproxy '*' -fsS --max-time 2 -o /dev/null "$url" 2>/dev/null; then return 0; fi
    remaining=$((remaining - 1))
    sleep 1
  done
  printf 'Staging app did not become ready at %s\n' "$url" >&2
  return 1
}

wait_for_app "http://127.0.0.1:$BACKEND_PORT/api/departments" "$backend_pid" "$backend_start"
wait_for_app "http://127.0.0.1:$FRONTEND_PORT/api/metrics" "$frontend_pid" "$frontend_start"
printf 'Staging ready at http://%s:%s and %s\n' "$PUBLIC_HOST" "$FRONTEND_PORT" "$API_URL"
