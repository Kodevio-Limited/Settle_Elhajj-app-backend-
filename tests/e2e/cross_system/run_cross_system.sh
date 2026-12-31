#!/usr/bin/env bash
# Runs API/cross-system checks (X1-X14 coverage) and admin Playwright UI pass.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/../../.." && pwd)"
cd "$ROOT"
python3 tests/api/qa_api_test.py
NODE_PATH="${NODE_PATH:-$HOME/.npm/_npx/e41f203b7505f1fb/node_modules}" node tests/e2e/admin/admin_qa.mjs
