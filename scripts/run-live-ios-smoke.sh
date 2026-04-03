#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
BACKEND_DIR="${ROOT_DIR}/backend"
BACKEND_BASE_URL="${BACKEND_BASE_URL:-http://127.0.0.1:3000}"
BACKEND_HOST="${BACKEND_HOST:-127.0.0.1}"
BACKEND_PORT="${BACKEND_PORT:-3000}"

cleanup() {
  if [[ -n "${BACKEND_PID:-}" ]]; then
    kill "${BACKEND_PID}" >/dev/null 2>&1 || true
    wait "${BACKEND_PID}" >/dev/null 2>&1 || true
  fi
}
trap cleanup EXIT

(
  cd "${BACKEND_DIR}"
  npm run build >/dev/null
  HOST="${BACKEND_HOST}" PORT="${BACKEND_PORT}" node dist/server.js
) >/tmp/expenseos-backend.log 2>&1 &
BACKEND_PID=$!

for _ in {1..30}; do
  if curl --silent --fail "${BACKEND_BASE_URL}/health" >/dev/null; then
    break
  fi
  sleep 1
done

curl --silent --fail "${BACKEND_BASE_URL}/health" >/dev/null

USE_BACKEND=1 \
BACKEND_BASE_URL="${BACKEND_BASE_URL}" \
BACKEND_USER_ID="${BACKEND_USER_ID:-demo-user}" \
BACKEND_POLL_INTERVAL_SECONDS="${BACKEND_POLL_INTERVAL_SECONDS:-30}" \
"${ROOT_DIR}/scripts/run-ios-smoke.sh"
