# Roadmap

## Table of Contents

- [Now — Plaid Live Auth](#now--plaid-live-auth)
- [Next](#next)
- [Later](#later)

## Now — Plaid Live Auth

**Branch:** `feat/plaid-live-auth`
**Plaid status:** Approved for testing with real data (development environment)

### Working and verified

| Component | Status | Detail |
|---|---|---|
| Plaid Gateway | Live | `link/token/create`, `public_token/exchange`, `accounts/balance/get`, `transactions/sync` (cursor-based) with `/transactions/get` fallback — all verified against sandbox API |
| Update mode | Live | `createUpdateModeLinkToken()` for re-auth flows (`ITEM_LOGIN_REQUIRED`) |
| Item removal | Live | `removeItem()` → `/item/remove` |
| Webhook classification | Live | `classifyWebhookEvent()` routes `TRANSACTIONS.*` and `ITEM.*` events to `sync_transactions`, `reauth_required`, `consent_refresh` |
| Backend routes (9) | Live | link-token, exchange, items, accounts, transactions, update-mode, item/remove, sync, webhook |
| Unit tests | 39/39 | Gateway logic, webhook classification, route integration via Fastify inject |
| PostgreSQL schema | Live | Drizzle ORM: users, plaid_items, accounts, transactions — auto-migration on startup |
| Spend routes | Live | Live Plaid → DB cache → mock data fallback chain |
| iOS LinkKit | Integrated | PlaidLinkController, LinkKit.xcframework in Vendor/ |
| TypeScript | Clean | `tsc --noEmit` passes |
| Env config | Live | Sandbox default, documented switch to development |

### Blocked — needs manual setup

| What | Why | How to unblock |
|---|---|---|
| **OAuth redirect URI** | Must register URI in Plaid Dashboard + configure iOS Universal Link with Apple App Site Association file | 1. Add `https://<tunnel>/plaid/oauth` to [Plaid Dashboard → API → Allowed redirect URIs](https://dashboard.plaid.com/developers/api) 2. Create `apple-app-site-association` JSON at `https://<tunnel>/.well-known/` 3. Set `PLAID_REDIRECT_URI` in `.env.local` |
| **Development mode (real banks)** | Current secret is sandbox-only; development uses separate keys on `https://production.plaid.com` | 1. Copy development secret from [Plaid Dashboard → Keys](https://dashboard.plaid.com/developers/keys) 2. Set `PLAID_SECRET=<dev-secret>` and `PLAID_ENV=development` in `.env.local` |
| **Full Production access** | Requires Plaid approval for OAuth institutions (Chase, BofA, Wells Fargo) | Request at [Plaid Dashboard → Production](https://dashboard.plaid.com/overview/production) — security questionnaire already submitted |

### Needs finishing

| What | Detail | Effort |
|---|---|---|
| **Webhook-triggered sync** | Webhooks are classified and logged but don't auto-trigger `transactionStore.saveTransactions()` | Small |
| **iOS → Backend Link flow** | PlaidLinkController calls `/v1/plaid/link-token` from backend, exchanges public token, refreshes dashboard | Small |
| **Access token encryption** | AES-256 encryption at rest for Plaid access tokens (committed in security questionnaire) | Medium |
| **E2E Maestro test** | Full Link → exchange → accounts display flow via Maestro on simulator | Medium |
| **Data retention policy** | 24-month transaction retention, 30-day grace period after disconnect — per submitted policy | Medium |
| **Token rotation** | `/item/access_token/invalidate` for rotating access tokens | Small |

## Next

- Finish OAuth-grade native Plaid Link support with associated domains and Apple App Site Association file
- Host OAuth redirect page on HTTPS domain
- Add Transactions webhook processing (`SYNC_UPDATES_AVAILABLE`, `DEFAULT_UPDATE`, `HISTORICAL_UPDATE`)
- Add reliable native UI smoke coverage for both mock and backend modes
- Implement user consent and privacy policy screens

## Later

- Expand to Investments, Income, and Statements products (access already requested)
- Add Enrich for better transaction categorization and merchant logos
- Add Recurring Transactions detection for subscription tracking
- Expand issuer coverage and data freshness reporting
- Add more exact payment projections and risk signals
- Support additional regional banking systems only if the unified ledger stays coherent
