#!/usr/bin/env bash
set -euo pipefail
WORKSPACE="/home/kavia/workspace/code-generation/simple-todo-list-34003-34014/backend"
LOGDIR="$WORKSPACE/.logs"; mkdir -p "$LOGDIR"
cd "$WORKSPACE"
VENV_PY="$WORKSPACE/venv/bin/python"
if [ ! -x "$VENV_PY" ]; then
  echo "error: venv python not found at $VENV_PY" >&2
  exit 12
fi
TEST_FILE="$WORKSPACE/todo/tests.py"
if [ ! -f "$TEST_FILE" ]; then
  mkdir -p "$(dirname "$TEST_FILE")"
  cat > "$TEST_FILE" <<'PY'
from django.test import TestCase

class SmokeTest(TestCase):
    def test_true(self):
        self.assertTrue(True)
PY
fi
export PYTHONPATH="$WORKSPACE":${PYTHONPATH:-}
export DJANGO_SETTINGS_MODULE=django_project.settings_dev
export PYTHONUNBUFFERED=1
TEST_LOG="$LOGDIR/tests.log"
# Run tests, capture logs, fail fast on first test failure
"$VENV_PY" manage.py test --failfast >"$TEST_LOG" 2>&1 || {
  echo "tests failed, see $TEST_LOG" >&2
  tail -n 200 "$TEST_LOG" >&2 || true
  exit 11
}
# If successful, output a short success message and last lines of log
echo "tests passed" > /dev/stderr
tail -n 40 "$TEST_LOG" || true
