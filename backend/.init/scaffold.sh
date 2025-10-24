#!/usr/bin/env bash
set -euo pipefail

# workspace from container context
WORKSPACE="/home/kavia/workspace/code-generation/simple-todo-list-34003-34014/backend"
cd "$WORKSPACE"

# Use venv python; fail clearly if venv python missing
VENV_PY="$WORKSPACE/venv/bin/python"
if [ ! -x "$VENV_PY" ]; then
  echo "ERROR: venv python not found at $VENV_PY. Run env setup step to create venv and install Django." >&2
  exit 2
fi

# Defensive: do not run startproject if package or manage.py already present
if [ -d "$WORKSPACE/django_project" ] || [ -f "$WORKSPACE/manage.py" ]; then
  echo "INFO: existing django_project directory or manage.py detected; skipping startproject" >&2
else
  # startproject placing package under django_project
  "$VENV_PY" -m django startproject django_project django_project
  # move manage.py up if django created it inside package
  if [ -f "$WORKSPACE/django_project/manage.py" ] && [ ! -f "$WORKSPACE/manage.py" ]; then
    mv "$WORKSPACE/django_project/manage.py" "$WORKSPACE/manage.py"
  fi
fi

# ensure todo app exists (idempotent)
if [ ! -d "$WORKSPACE/todo" ]; then
  # manage.py must exist now; fail if it doesn't
  if [ ! -f "$WORKSPACE/manage.py" ]; then
    echo "ERROR: manage.py missing; cannot create app. Aborting." >&2
    exit 3
  fi
  "$VENV_PY" "$WORKSPACE/manage.py" startapp todo
fi

# create settings_dev.py without overwriting existing
SETTINGS_DEV="$WORKSPACE/django_project/settings_dev.py"
if [ ! -f "$SETTINGS_DEV" ]; then
  cat > "$SETTINGS_DEV" <<'PY'
from .settings import *
# Development overrides (container-local dev only)
ALLOWED_HOSTS = ['*']
DEBUG = True
# fallback secret key if not provided by base settings
try:
    SECRET_KEY
except NameError:
    SECRET_KEY = 'dev-secret-key-please-change'
# ensure todo present without blindly mutating if INSTALLED_APPS missing
if 'INSTALLED_APPS' in globals():
    apps = list(INSTALLED_APPS) if not isinstance(INSTALLED_APPS, list) else INSTALLED_APPS
    if 'todo' not in apps:
        INSTALLED_APPS = ['todo'] + apps
PY
fi

# minimal model if absent
if [ ! -f "$WORKSPACE/todo/models.py" ]; then
  cat > "$WORKSPACE/todo/models.py" <<'PY'
from django.db import models

class Item(models.Model):
    title = models.CharField(max_length=200)
    done = models.BooleanField(default=False)

    def __str__(self):
        return self.title
PY
fi

# ensure manage.py is executable (best-effort)
chmod +x "$WORKSPACE/manage.py" || true

echo "OK: scaffold step completed (idempotent)."
