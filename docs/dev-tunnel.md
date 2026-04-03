# Dev Tunnel

## Table of Contents

- [Purpose](#purpose)
- [Usage](#usage)
- [Outputs](#outputs)

## Purpose

Use the tunnel helper when you need a temporary HTTPS URL for local Plaid development, especially for:

- `EXPENSEOS_API_BASE_URL`
- `PLAID_REDIRECT_URI`
- `PLAID_WEBHOOK_URL`

## Usage

Start or target a local backend on port `3000` and print the tunnel-derived env values:

```bash
scripts/run-dev-tunnel.sh --start-backend
```

Target an already running backend without starting a new process:

```bash
scripts/run-dev-tunnel.sh
```

Write the generated env fragment to a file:

```bash
scripts/run-dev-tunnel.sh --start-backend --write-env .derived/dev-tunnel.env
```

## Outputs

The script prints:

- `EXPENSEOS_API_BASE_URL=https://<trycloudflare-host>`
- `PLAID_REDIRECT_URI=https://<trycloudflare-host>/plaid/oauth/callback`
- `PLAID_WEBHOOK_URL=https://<trycloudflare-host>/v1/plaid/webhook`
