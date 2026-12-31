#!/usr/bin/env bash
# Gate script: refuses to claim a mobile E2E pass without a device + mailbox.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/../../.." && pwd)"
if [ ! -f "$ROOT/.env.qa" ]; then echo "BLOCKED: .env.qa missing"; exit 2; fi
if ! grep -q '^TEST_MAILBOX=' "$ROOT/.env.qa" || grep -q '^TEST_MAILBOX=UNKNOWN' "$ROOT/.env.qa"; then
  echo "BLOCKED: TEST_MAILBOX not configured in .env.qa"; exit 2
fi
if ! adb devices | grep -qE '\tdevice$'; then echo "BLOCKED: no Android device/emulator connected"; exit 2; fi
echo "Ready: run Flutter integration tests against BACKEND_URL from .env.qa, then record screenshots."
