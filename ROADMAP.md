# Roadmap

## Table of Contents

- [Now](#now)
- [Next](#next)
- [Later](#later)

## Now

- Load sandbox Plaid credentials from the repo root `.env.local`.
- Keep `/v1/plaid/public-token/exchange` app-safe by never returning Plaid access tokens to the client.
- Preserve the minimalist ledger UI that shows exact card names, due dates, statement balances, and totals.
- Prefer live Plaid-backed snapshot data over mock data once a user links an Item.

## Next

- Add persistent item storage and webhook-driven refreshes in the backend.
- Finish OAuth-grade native Plaid Link support with associated domains and redirect handling.
- Add reliable native UI smoke coverage for both mock and backend modes.

## Later

- Expand issuer coverage and data freshness reporting.
- Add more exact payment projections and risk signals.
- Support additional regional banking systems only if the unified ledger stays coherent.
