# Linux process identity and shutdown helpers shared by the SIT launchers.

process_started_at() {
  case "$1" in ''|*[!0-9]*) return 1 ;; esac
  [ "$1" -gt 1 ] 2>/dev/null || return 1
  stat_line=$(cat "/proc/$1/stat" 2>/dev/null) || return 1
  printf '%s\n' "${stat_line##*) }" | awk '$1 != "Z" && NF >= 20 { print $20; alive = 1 } END { if (!alive) exit 1 }'
}

same_process() {
  [ -n "$2" ] && [ "$(process_started_at "$1")" = "$2" ]
}

stop_tracked_process() {
  same_process "$1" "$2" || return 0
  kill -TERM "$1" 2>/dev/null || { same_process "$1" "$2" && return 1; return 0; }
  for attempt in 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15 16 17 18 19 20; do
    same_process "$1" "$2" || return 0
    sleep 1
  done
  printf 'PID %s did not stop within 20 seconds.\n' "$1" >&2
  return 1
}

stop_staging_apps() {
  [ -f "$PID_FILE" ] || return 0
  stop_failed=0
  for app in BACKEND FRONTEND; do
    pid=$(sed -n "s/^${app}_PID=//p" "$PID_FILE")
    started=$(sed -n "s/^${app}_START=//p" "$PID_FILE")
    current=$(process_started_at "$pid") || continue

    # Older staging deployments recorded only the PID. Verify the Node process
    # and its checkout directory before allowing that PID to be stopped.
    if [ -z "$started" ]; then
      case "$app" in
        BACKEND) app_dir="$ROOT_DIR/university_backend"; entry_pattern='^dist/(src/)?main\.js$' ;;
        FRONTEND) app_dir="$ROOT_DIR/university_frontend"; entry_pattern='^\.next/standalone/|^next-server|^npm exec next start' ;;
      esac
      case "$(readlink "/proc/$pid/exe" 2>/dev/null)" in
        */node|*/nodejs) ;;
        *) continue ;;
      esac
      [ "$(readlink "/proc/$pid/cwd" 2>/dev/null)" = "$app_dir" ] || continue
      tr '\000' '\n' < "/proc/$pid/cmdline" | grep -Eq "$entry_pattern" || continue
      started=$current
    fi

    if ! stop_tracked_process "$pid" "$started"; then
      stop_failed=1
    fi
  done
  if [ "$stop_failed" -eq 0 ]; then
    rm -- "$PID_FILE"
  else
    return 1
  fi
}
