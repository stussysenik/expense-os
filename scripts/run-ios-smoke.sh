#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
DERIVED_DATA_PATH="${ROOT_DIR}/build"
SIMULATOR_NAME="${SIMULATOR_NAME:-iPhone 16 Pro}"
PLATFORM_VERSION="${PLATFORM_VERSION:-26.4}"
APP_ID="com.s3nik.expenseos"
USE_BACKEND="${USE_BACKEND:-0}"
BACKEND_BASE_URL="${BACKEND_BASE_URL:-http://127.0.0.1:3000}"
BACKEND_USER_ID="${BACKEND_USER_ID:-demo-user}"
BACKEND_POLL_INTERVAL_SECONDS="${BACKEND_POLL_INTERVAL_SECONDS:-30}"

SIMULATOR_UDID="$(
  xcrun simctl list devices available | \
    sed -n "/^-- iOS ${PLATFORM_VERSION} --$/,/^-- /p" | \
    grep -F "${SIMULATOR_NAME}" | \
    head -n 1 | \
    perl -nle 'print $1 if /\(([A-F0-9-]+)\)/'
)"

if [[ -z "${SIMULATOR_UDID}" ]]; then
  echo "Unable to find simulator '${SIMULATOR_NAME}' on iOS ${PLATFORM_VERSION}."
  exit 1
fi

xcrun simctl boot "${SIMULATOR_UDID}" >/dev/null 2>&1 || true
xcrun simctl bootstatus "${SIMULATOR_UDID}" -b
open -a Simulator --args -CurrentDeviceUDID "${SIMULATOR_UDID}" >/dev/null 2>&1 || true

xcodebuild \
  -project "${ROOT_DIR}/ExpenseOS.xcodeproj" \
  -scheme ExpenseOS \
  -destination "id=${SIMULATOR_UDID}" \
  -derivedDataPath "${DERIVED_DATA_PATH}" \
  CODE_SIGNING_ALLOWED=NO \
  build

APP_PATH="${DERIVED_DATA_PATH}/Build/Products/Debug-iphonesimulator/ExpenseOS.app"

if [[ ! -d "${APP_PATH}" ]]; then
  echo "Built app not found at ${APP_PATH}"
  exit 1
fi

xcrun simctl install "${SIMULATOR_UDID}" "${APP_PATH}"

if [[ "${USE_BACKEND}" == "1" ]]; then
  xcrun simctl spawn "${SIMULATOR_UDID}" defaults write "${APP_ID}" expenseos.backend.mode live
  xcrun simctl spawn "${SIMULATOR_UDID}" defaults write "${APP_ID}" expenseos.api-base-url "${BACKEND_BASE_URL}"
  xcrun simctl spawn "${SIMULATOR_UDID}" defaults write "${APP_ID}" expenseos.backend.user-id "${BACKEND_USER_ID}"
  xcrun simctl spawn "${SIMULATOR_UDID}" defaults write "${APP_ID}" expenseos.backend.poll-interval-seconds "${BACKEND_POLL_INTERVAL_SECONDS}"
else
  xcrun simctl spawn "${SIMULATOR_UDID}" defaults delete "${APP_ID}" expenseos.backend.mode >/dev/null 2>&1 || true
  xcrun simctl spawn "${SIMULATOR_UDID}" defaults delete "${APP_ID}" expenseos.api-base-url >/dev/null 2>&1 || true
  xcrun simctl spawn "${SIMULATOR_UDID}" defaults delete "${APP_ID}" expenseos.backend.user-id >/dev/null 2>&1 || true
  xcrun simctl spawn "${SIMULATOR_UDID}" defaults delete "${APP_ID}" expenseos.backend.poll-interval-seconds >/dev/null 2>&1 || true
fi

maestro test \
  --udid "${SIMULATOR_UDID}" \
  "${ROOT_DIR}/.maestro/smoke.yaml"
