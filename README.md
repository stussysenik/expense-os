# ExpenseOS

One exact number — every card, every due date, always current.

---

SwiftUI debt dashboard. Shows the total you owe, which cards hold it, when each is due, and how fresh the data is. One screen. One snapshot. No navigation required.

## What it is

- **App** — SwiftUI dashboard with totals, card names, due dates, balances, spend, a derived score, and a payment plan
- **Widget** — same snapshot, at a glance
- **Core** — shared domain models in `ExpenseOSCore`
- **Backend** — Convex (TypeScript): auth + 2FA, encrypted Plaid integration, transaction sync, and reactive projection

US-first via Plaid. Live data when linked, mock data until then.

## Status

**Working** — Convex secure finance hub: account auth + TOTP 2FA, AES-256-encrypted Plaid link/exchange, incremental transaction sync (24-month retention), server-side spend aggregation + derived Debt Pressure score, forward-ordered payment plan, and signature-verified Plaid webhooks. Backend suite green (`vitest`), iOS builds on the simulator.

**In progress** — production cutover: live Plaid sandbox end-to-end validation, Maestro E2E, and widget surfacing of spend/score/next-payment (pending the app-group entitlement fix).

**Legacy** — the Fastify backend (`backend/`) is retired from production paths and kept only as an optional local Plaid sandbox harness.

## Run

```sh
xcodegen generate
```

Build / run / test the app on a simulator (FlowDeck wraps xcodebuild + simctl):

```sh
flowdeck build --scheme ExpenseOS --simulator "iPhone 17 Pro Max"
flowdeck run   --scheme ExpenseOS --simulator "iPhone 17 Pro Max"
```

Backend (Convex) — keep the dev watcher running so functions stay in sync:

```sh
npx convex dev      # watcher + local deployment
npx vitest run      # backend tests
```

Convex env (set with `npx convex env set <KEY> <VALUE>`):
Required: `ENCRYPTION_MASTER_KEY` (envelope-encryption master key).
For live Plaid: `PLAID_ENV` (`sandbox` default), `PLAID_CLIENT_ID`, `PLAID_SECRET`.
Optional: `PLAID_REDIRECT_URI`, `PLAID_WEBHOOK_URL` (`<CONVEX_SITE_URL>/plaid/webhook`), `RESEND_API_KEY` (email; logs to console if unset).
Without Plaid credentials the backend runs a deterministic mock gateway.

## Structure

```
ExpenseOS/        App and SwiftUI views
ExpenseOSCore/    Domain models, projection, services
ExpenseOSWidget/  WidgetKit extension
ExpenseOSTests/   Unit tests
convex/           Convex backend: auth, 2FA, Plaid, sync, snapshot, payments
backend/          Legacy Fastify API (optional local Plaid sandbox harness)
openspec/         Specs and change proposals
docs/             Architecture, scoring, flow references
```

## Docs

[Tech Stack](./TECHSTACK.md) · [Vision](./VISION.md) · [Roadmap](./ROADMAP.md)

[Architecture](./docs/architecture.md) · [Flow Deck](./docs/flowdeck.md) · [Scoring](./docs/scoring.md) · [OpenAPI](./docs/spec/openapi.yaml)

## Dev tunnel

`scripts/run-dev-tunnel.sh` — temporary HTTPS tunnel for local Plaid work. See [usage](./docs/dev-tunnel.md).
