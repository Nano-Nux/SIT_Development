#!/bin/sh
set -eu
umask 077

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
PID_FILE="$ROOT_DIR/.staging_pids"
STATE_DIR="$ROOT_DIR/university_backend/.tmp"
. "$ROOT_DIR/scripts/process-state.sh"

mkdir -p "$STATE_DIR"
exec 8>"$STATE_DIR/staging.lock"
if ! flock -n 8; then
  printf 'A staging deployment is in progress. Wait for it to finish before stopping the apps.\n' >&2
  exit 1
fi

stop_staging_apps
printf 'Tracked staging apps stopped. Manage SeaweedFS through Docker Compose.\n'
