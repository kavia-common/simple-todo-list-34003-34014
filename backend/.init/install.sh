#!/usr/bin/env bash
set -euo pipefail
WORKSPACE="/home/kavia/workspace/code-generation/simple-todo-list-34003-34014/backend"
LOGDIR="$WORKSPACE/.logs"; mkdir -p "$LOGDIR"
cd "$WORKSPACE"
# verify python3 and minimum version
PY_MAJOR=$(python3 -c 'import sys; print(sys.version_info[0])')
PY_MIN=$(python3 -c 'import sys; print(sys.version_info[1])')
if [ "$PY_MAJOR" -lt 3 ] || [ "$PY_MIN" -lt 8 ]; then
  echo "ERROR: Python >=3.8 required, found ${PY_MAJOR}.${PY_MIN}" >&2; exit 2
fi
# ensure python3-venv available
if ! python3 - <<'PY' >/dev/null 2>&1
import venv
print(venv.__name__)
PY
then
  sudo apt-get update -qq && sudo apt-get install -y -qq python3-venv >/dev/null
fi
# create venv idempotent
if [ ! -d "$WORKSPACE/venv" ]; then
  python3 -m venv "$WORKSPACE/venv"
fi
VENV_PIP="$WORKSPACE/venv/bin/pip"
VENV_PY="$WORKSPACE/venv/bin/python"
# ensure pip exists
if ! "$VENV_PIP" --version >/dev/null 2>&1; then
  echo "ERROR: venv pip missing" >&2; exit 3
fi
# upgrade pip/setuptools/wheel and install Django; capture logs
PIP_LOG="$LOGDIR/pip-install.log"
"$VENV_PIP" install --upgrade pip setuptools wheel >"$PIP_LOG" 2>&1 || { echo "pip upgrade failed, see $PIP_LOG" >&2; tail -n 200 "$PIP_LOG" >&2; exit 4; }
"$VENV_PIP" install "Django==4.3.6" >>"$PIP_LOG" 2>&1 || { echo "Django install failed, see $PIP_LOG" >&2; tail -n 200 "$PIP_LOG" >&2; exit 5; }
# optional global env export (opt-in). Operator can set EXPORT_GLOBAL_ENV=1 to permit write
if [ "${EXPORT_GLOBAL_ENV:-0}" = "1" ]; then
  ENV_FILE="/etc/profile.d/python_unbuffered.sh"
  if sudo -n true 2>/dev/null; then
    if ! sudo test -f "$ENV_FILE" || ! sudo grep -q "PYTHONUNBUFFERED=1" "$ENV_FILE" >/dev/null 2>&1; then
      echo "export PYTHONUNBUFFERED=1" | sudo tee "$ENV_FILE" >/dev/null
      sudo chmod 644 "$ENV_FILE" || true
    fi
  else
    echo "INFO: EXPORT_GLOBAL_ENV=1 requested but sudo not available; skipping global write" >&2
  fi
fi
# verify django import
"$VENV_PY" - <<'PY'
import django
print('django', django.get_version())
PY
