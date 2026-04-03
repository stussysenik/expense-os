#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
DERIVED_DATA_PATH="${ROOT_DIR}/.derived"
DEVICE_NAME="${DEVICE_NAME:-iPhone 16 Pro}"

if ! command -v maestro >/dev/null 2>&1; then
  echo "maestro is not installed" >&2
  exit 1
fi

UDID="$(
  xcrun simctl list devices available |
    awk -F '[()]' -v device="${DEVICE_NAME}" '$0 ~ device && $0 !~ /unavailable/ { print $2; exit }'
)"

if [[ -z "${UDID}" ]]; then
  echo "No available simulator found for ${DEVICE_NAME}" >&2
  exit 1
fi

xcrun simctl boot "${UDID}" >/dev/null 2>&1 || true
xcrun simctl bootstatus "${UDID}" -b
xcrun simctl terminate "${UDID}" com.s3nik.expenseos >/dev/null 2>&1 || true
xcrun simctl uninstall "${UDID}" com.s3nik.expenseos >/dev/null 2>&1 || true

xcodebuild \
  -project "${ROOT_DIR}/ExpenseOS.xcodeproj" \
  -scheme ExpenseOS \
  -destination "id=${UDID}" \
  -derivedDataPath "${DERIVED_DATA_PATH}" \
  CODE_SIGNING_ALLOWED=NO \
  build

APP_PATH="${DERIVED_DATA_PATH}/Build/Products/Debug-iphonesimulator/ExpenseOS.app"

if [[ ! -d "${APP_PATH}" ]]; then
  echo "Built app not found at ${APP_PATH}" >&2
  exit 1
fi

xcrun simctl install "${UDID}" "${APP_PATH}"
xcrun simctl launch "${UDID}" com.s3nik.expenseos >/dev/null

mkdir -p "${ROOT_DIR}/artifacts/maestro"

maestro test \
  --udid "${UDID}" \
  --format junit \
  --output "${ROOT_DIR}/artifacts/maestro/junit.xml" \
  --test-output-dir "${ROOT_DIR}/artifacts/maestro" \
  "${ROOT_DIR}/.maestro/smoke.yaml"
