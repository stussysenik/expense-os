#!/usr/bin/env bash
#
# Deploy the ExpenseOS Appwrite backend: push collections + functions from
# appwrite.json, then set each function's environment variables from .env.local.
#
# Prerequisites (run once, interactively — the CLI login cannot be automated here):
#   brew install appwrite-cli
#   appwrite login
#   appwrite init project        # or link this dir to an existing project
#
# Usage:
#   ./scripts/deploy-appwrite.sh
#
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
ENV_FILE="$ROOT/.env.local"

if [[ ! -f "$ENV_FILE" ]]; then
  echo "error: $ENV_FILE not found" >&2
  exit 1
fi

# Load .env.local (KEY=VALUE lines).
set -a
# shellcheck disable=SC1090
source "$ENV_FILE"
set +a

: "${APPWRITE_ENDPOINT:?set APPWRITE_ENDPOINT in .env.local}"
: "${APPWRITE_PROJECT_ID:?set APPWRITE_PROJECT_ID in .env.local}"
: "${APPWRITE_API_KEY:?set APPWRITE_API_KEY in .env.local}"
: "${APPWRITE_DATABASE_ID:?set APPWRITE_DATABASE_ID in .env.local}"
: "${PLAID_CLIENT_ID:?set PLAID_CLIENT_ID in .env.local}"
: "${PLAID_ENV:=sandbox}"

# Pick the Plaid secret matching the target environment.
case "$PLAID_ENV" in
  production) PLAID_SECRET="${PLAID_PRODUCTION_SECRET:?set PLAID_PRODUCTION_SECRET}" ;;
  *)          PLAID_SECRET="${PLAID_SANDBOX_SECRET:?set PLAID_SANDBOX_SECRET}" ;;
esac

echo "==> Pushing collections and functions from appwrite.json (PLAID_ENV=$PLAID_ENV)"
appwrite push collections --all
appwrite push functions --all

# Create (or replace) a function variable. Re-runs fail the create harmlessly if the
# variable already exists; delete it in the console or via the CLI to change a value.
set_var() {
  local fid="$1" key="$2" val="$3"
  if ! appwrite functions create-variable \
        --function-id "$fid" --key "$key" --value "$val" >/dev/null 2>&1; then
    echo "  ~ $key already set on $fid (skipped)"
  else
    echo "  + $key -> $fid"
  fi
}

APPWRITE_FUNCTIONS=(plaid-create-link-token plaid-exchange-public-token compute-dashboard)
PLAID_FUNCTIONS=(plaid-create-link-token plaid-exchange-public-token)

echo "==> Setting shared Appwrite variables"
for fid in "${APPWRITE_FUNCTIONS[@]}"; do
  set_var "$fid" APPWRITE_ENDPOINT    "$APPWRITE_ENDPOINT"
  set_var "$fid" APPWRITE_PROJECT_ID  "$APPWRITE_PROJECT_ID"
  set_var "$fid" APPWRITE_API_KEY     "$APPWRITE_API_KEY"
  set_var "$fid" APPWRITE_DATABASE_ID "$APPWRITE_DATABASE_ID"
done

echo "==> Setting Plaid variables"
for fid in "${PLAID_FUNCTIONS[@]}"; do
  set_var "$fid" PLAID_CLIENT_ID "$PLAID_CLIENT_ID"
  set_var "$fid" PLAID_SECRET    "$PLAID_SECRET"
  set_var "$fid" PLAID_ENV       "$PLAID_ENV"
done

echo "==> Done. Point the iOS app at this project with:"
echo "    EXPENSEOS_APPWRITE_PROJECT_ID=$APPWRITE_PROJECT_ID"
