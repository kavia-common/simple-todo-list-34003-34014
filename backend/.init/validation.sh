#!/usr/bin/env bash
set -euo pipefail

# Validation script: start Django dev server (--noreload), probe HTTP, stop cleanly (pgid kill + trap)
WORKSPACE="/home/kavia/workspace/code-generation/simple-todo-list-34003-34014/backend"
LOGDIR="$WORKSPACE/.logs"; mkdir -p "$LOGDIR"
cd "$WORKSPACE"
VENV_PY="$WORKSPACE/venv/bin/python"
if [ ! -x "$VENV_PY" ]; then
  echo "ERROR: expected venv python at $VENV_PY not found or not executable" >&2
  exit 3
fi
export PYTHONPATH="$WORKSPACE":${PYTHONPATH:-}
export PYTHONUNBUFFERED=1
export DJANGO_SETTINGS_MODULE=django_project.settings_dev
SERVER_LOG="$LOGDIR/django_dev_server.log"
OUT="$LOGDIR/django_validation_result.txt"
: >"$SERVER_LOG" || true
: >"$OUT" || true

# Start server in its own process group to reliably kill group later; use --noreload to avoid autoreloader
setsid "$VENV_PY" manage.py runserver 0.0.0.0:8000 --noreload >"$SERVER_LOG" 2>&1 &
PID=$!
# get PGID for process-group kill; fallback to PID
PGID=$(ps -o pgid= -p "$PID" 2>/dev/null | tr -d ' ' || echo "$PID")

cleanup(){
  echo "Cleaning up server (pgid=$PGID, pid=$PID)" >>"$OUT" || true
  # try group kill first
  if kill -0 "-$PGID" >/dev/null 2>&1; then
    kill -TERM "-$PGID" >/dev/null 2>&1 || true
    sleep 1
    if kill -0 "-$PGID" >/dev/null 2>&1; then
      kill -KILL "-$PGID" >/dev/null 2>&1 || true
    fi
  else
    if kill -0 "$PID" >/dev/null 2>&1; then
      kill -TERM "$PID" >/dev/null 2>&1 || true
    fi
  fi
}
trap cleanup EXIT

# readiness probe
wait_for_http(){
  local retries=0; local max=20
  while [ $retries -lt $max ]; do
    # quick check for obvious server bind failure in logs
    if grep -Ei "(address already in use|permission denied|could not bind|bind\(|port is already in use)" "$SERVER_LOG" >/dev/null 2>&1; then
      echo "Detected bind/network error in server log" >&2
      return 2
    fi
    if curl -sS --max-time 2 http://127.0.0.1:8000/ >/dev/null 2>&1; then
      return 0
    fi
    sleep 1; retries=$((retries+1))
  done
  return 1
}

if wait_for_http; then
  HTTP_STATUS=$(curl -s -o /dev/null -w "%{http_code}" http://127.0.0.1:8000/ || echo 000)
  echo "server_pid=$PID" >"$OUT"
  echo "server_pgid=$PGID" >>"$OUT"
  echo "http_status=$HTTP_STATUS" >>"$OUT"
else
  ret=$?
  if [ "$ret" -eq 2 ]; then
    echo "server failed due to bind/network error; see $SERVER_LOG" >&2
    echo "http_status=000" >"$OUT"
    tail -n 200 "$SERVER_LOG" >&2 || true
    exit 12
  else
    echo "server failed to respond within timeout; see $SERVER_LOG" >&2
    tail -n 200 "$SERVER_LOG" >&2 || true
    echo "http_status=000" >"$OUT"
    exit 12
  fi
fi

# append recent server logs and print outcome (trap will cleanup)
tail -n 200 "$SERVER_LOG" >>"$OUT" 2>/dev/null || true
cat "$OUT"
