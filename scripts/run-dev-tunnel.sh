#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
BACKEND_HOST="${BACKEND_HOST:-127.0.0.1}"
BACKEND_PORT="${BACKEND_PORT:-3000}"
BACKEND_URL="http://${BACKEND_HOST}:${BACKEND_PORT}"
REDIRECT_PATH="${REDIRECT_PATH:-/plaid/oauth/callback}"
WEBHOOK_PATH="${WEBHOOK_PATH:-/v1/plaid/webhook}"
BACKEND_COMMAND=""
WRITE_ENV_PATH=""
BACKEND_LOG_FILE=""
TUNNEL_LOG_FILE=""
BACKEND_PID=""
TUNNEL_PID=""
TAIL_PID=""
TUNNEL_WATCHER_PID=""

usage() {
  cat <<'EOF'
Usage: scripts/run-dev-tunnel.sh [options]

Options:
  --backend-port PORT      Local backend port to expose. Default: 3000
  --backend-host HOST      Local backend host to expose. Default: 127.0.0.1
  --start-backend          Start `npm --prefix backend run dev` before tunneling
  --backend-command CMD    Start a custom backend command before tunneling
  --redirect-path PATH     Path appended to the tunnel for PLAID_REDIRECT_URI
  --webhook-path PATH      Path appended to the tunnel for PLAID_WEBHOOK_URL
  --write-env FILE         Write export lines to FILE
  --help                   Show this help

The script prints:
  EXPENSEOS_API_BASE_URL
  PLAID_REDIRECT_URI
  PLAID_WEBHOOK_URL
EOF
}

cleanup() {
  local exit_code=$?

  if [[ -n "${TAIL_PID}" ]]; then
    kill "${TAIL_PID}" >/dev/null 2>&1 || true
    wait "${TAIL_PID}" >/dev/null 2>&1 || true
  fi

  if [[ -n "${TUNNEL_WATCHER_PID}" ]]; then
    kill "${TUNNEL_WATCHER_PID}" >/dev/null 2>&1 || true
    wait "${TUNNEL_WATCHER_PID}" >/dev/null 2>&1 || true
  fi

  if [[ -n "${TUNNEL_PID}" ]]; then
    kill "${TUNNEL_PID}" >/dev/null 2>&1 || true
    wait "${TUNNEL_PID}" >/dev/null 2>&1 || true
  fi

  if [[ -n "${BACKEND_PID}" ]]; then
    kill "${BACKEND_PID}" >/dev/null 2>&1 || true
    wait "${BACKEND_PID}" >/dev/null 2>&1 || true
  fi

  [[ -n "${BACKEND_LOG_FILE}" && -f "${BACKEND_LOG_FILE}" ]] && rm -f "${BACKEND_LOG_FILE}"
  [[ -n "${TUNNEL_LOG_FILE}" && -f "${TUNNEL_LOG_FILE}" ]] && rm -f "${TUNNEL_LOG_FILE}"

  return "${exit_code}"
}

wait_for_backend() {
  local deadline=$((SECONDS + 45))

  until curl --silent --fail "${BACKEND_URL}/health" >/dev/null 2>&1; do
    if (( SECONDS >= deadline )); then
      echo "Backend did not become ready at ${BACKEND_URL}/health" >&2
      [[ -n "${BACKEND_LOG_FILE}" && -f "${BACKEND_LOG_FILE}" ]] && cat "${BACKEND_LOG_FILE}" >&2 || true
      exit 1
    fi

    if [[ -n "${BACKEND_PID}" ]] && ! kill -0 "${BACKEND_PID}" >/dev/null 2>&1; then
      echo "Backend process exited before it became ready." >&2
      [[ -n "${BACKEND_LOG_FILE}" && -f "${BACKEND_LOG_FILE}" ]] && cat "${BACKEND_LOG_FILE}" >&2 || true
      exit 1
    fi

    sleep 1
  done
}

write_env_file() {
  local tunnel_url="$1"
  local output_path="$2"

  mkdir -p "$(dirname "${output_path}")"
  cat >"${output_path}" <<EOF
export EXPENSEOS_API_BASE_URL="${tunnel_url}"
export PLAID_REDIRECT_URI="${tunnel_url}${REDIRECT_PATH}"
export PLAID_WEBHOOK_URL="${tunnel_url}${WEBHOOK_PATH}"
EOF
}

start_backend_if_requested() {
  if [[ -z "${BACKEND_COMMAND}" ]]; then
    return
  fi

  BACKEND_LOG_FILE="$(mktemp "${TMPDIR:-/tmp}/expenseos-backend.XXXXXX.log")"
  (
    cd "${ROOT_DIR}"
    bash -lc "${BACKEND_COMMAND}"
  ) >"${BACKEND_LOG_FILE}" 2>&1 &
  BACKEND_PID=$!
}

extract_tunnel_url() {
  local log_file="$1"
  local deadline=$((SECONDS + 45))
  local url=""

  until [[ -n "${url}" ]]; do
    url="$(grep -Eo 'https://[A-Za-z0-9.-]+\.trycloudflare\.com' "${log_file}" | head -n 1 || true)"

    if [[ -n "${url}" ]]; then
      printf '%s' "${url}"
      return 0
    fi

    if (( SECONDS >= deadline )); then
      echo "Timed out waiting for Cloudflare quick tunnel URL." >&2
      [[ -f "${log_file}" ]] && cat "${log_file}" >&2 || true
      exit 1
    fi

    if [[ -n "${TUNNEL_PID}" ]] && ! kill -0 "${TUNNEL_PID}" >/dev/null 2>&1; then
      echo "Cloudflare tunnel exited before producing a URL." >&2
      [[ -f "${log_file}" ]] && cat "${log_file}" >&2 || true
      exit 1
    fi

    sleep 1
  done
}

main() {
  while [[ $# -gt 0 ]]; do
    case "$1" in
      --backend-port)
        BACKEND_PORT="$2"
        BACKEND_URL="http://${BACKEND_HOST}:${BACKEND_PORT}"
        shift 2
        ;;
      --backend-host)
        BACKEND_HOST="$2"
        BACKEND_URL="http://${BACKEND_HOST}:${BACKEND_PORT}"
        shift 2
        ;;
      --start-backend)
        BACKEND_COMMAND="${BACKEND_COMMAND:-npm --prefix backend run dev}"
        shift
        ;;
      --backend-command)
        BACKEND_COMMAND="$2"
        shift 2
        ;;
      --redirect-path)
        REDIRECT_PATH="$2"
        shift 2
        ;;
      --webhook-path)
        WEBHOOK_PATH="$2"
        shift 2
        ;;
      --write-env)
        WRITE_ENV_PATH="$2"
        shift 2
        ;;
      --help)
        usage
        exit 0
        ;;
      *)
        echo "Unknown option: $1" >&2
        usage >&2
        exit 1
        ;;
    esac
  done

  if ! command -v cloudflared >/dev/null 2>&1; then
    echo "cloudflared is not installed or not on PATH." >&2
    exit 1
  fi

  trap cleanup EXIT INT TERM

  start_backend_if_requested
  wait_for_backend

  TUNNEL_LOG_FILE="$(mktemp "${TMPDIR:-/tmp}/expenseos-tunnel.XXXXXX.log")"
  cloudflared tunnel --no-autoupdate --url "${BACKEND_URL}" >"${TUNNEL_LOG_FILE}" 2>&1 &
  TUNNEL_PID=$!

  local tunnel_url
  tunnel_url="$(extract_tunnel_url "${TUNNEL_LOG_FILE}")"

  printf 'EXPENSEOS_API_BASE_URL=%s\n' "${tunnel_url}"
  printf 'PLAID_REDIRECT_URI=%s\n' "${tunnel_url}${REDIRECT_PATH}"
  printf 'PLAID_WEBHOOK_URL=%s\n' "${tunnel_url}${WEBHOOK_PATH}"

  if [[ -n "${WRITE_ENV_PATH}" ]]; then
    write_env_file "${tunnel_url}" "${WRITE_ENV_PATH}"
    printf 'Wrote env fragment to %s\n' "${WRITE_ENV_PATH}"
  fi

  echo "Cloudflare tunnel is running. Press Ctrl-C to stop it."
  tail -n +1 -f "${TUNNEL_LOG_FILE}" &
  TAIL_PID=$!

  (
    while kill -0 "${TUNNEL_PID}" >/dev/null 2>&1; do
      sleep 1
    done

    if [[ -n "${TAIL_PID}" ]]; then
      kill "${TAIL_PID}" >/dev/null 2>&1 || true
    fi
  ) &
  TUNNEL_WATCHER_PID=$!

  wait "${TAIL_PID}"
}

main "$@"
