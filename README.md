# ExpenseOS

One exact number — every card, every due date, always current.

---

SwiftUI debt dashboard. Shows the total you owe, which cards hold it, when each is due, and how fresh the data is. One screen. One snapshot. No navigation required.

## What it is

- **App** — SwiftUI dashboard with totals, card names, due dates, balances, spend, a derived score, and a payment plan
- **Widget** — same snapshot, at a glance
- **Core** — shared domain models in `ExpenseOSCore`
- **Backend** — Appwrite Cloud: Account auth (email/password + TOTP MFA + recovery), Plaid link/exchange Functions, and a `compute-dashboard` projection Function

US-first via Plaid. Live data when linked, mock data until then.

## Status

**Working** — Appwrite migration: native Account auth (email/password, TOTP MFA, recovery), Plaid Link create/exchange through session-authenticated Functions, and a `compute-dashboard` rollup (owed-now, 7/30-day due windows, next due date, internal Debt Pressure score) backed by Plaid Liabilities. Rollup math green (`pnpm test`), iOS builds on the simulator.

**In progress** — backend deploy (`appwrite push` + Plaid secrets), live sandbox end-to-end validation, and Maestro E2E.

**Not yet reimplemented on Appwrite** — incremental transaction sync, signed Plaid webhooks, and the forward-ordered payment plan (these lived in the retired Convex backend).

## Run

```sh
xcodegen generate
```

Build / run / test the app on a simulator (FlowDeck wraps xcodebuild + simctl):

```sh
flowdeck build --scheme ExpenseOS --simulator "iPhone 17 Pro Max"
flowdeck run   --scheme ExpenseOS --simulator "iPhone 17 Pro Max"
```

Backend (Appwrite) — deploy the collections + Functions, then point the app at the project:

```sh
brew install appwrite-cli && appwrite login   # one time
./scripts/deploy-appwrite.sh                   # push from appwrite.json + set variables
pnpm test                                      # compute-dashboard rollup tests
```

Fill `APPWRITE_*` and `PLAID_*` in `.env.local` first (`PLAID_ENV` defaults to `sandbox`).
See [`appwrite/README.md`](./appwrite/README.md) for the full flow. Without linked
accounts the dashboard shows a deterministic mock snapshot.

## Structure

```
ExpenseOS/        App and SwiftUI views
ExpenseOSCore/    Domain models, projection, services
ExpenseOSWidget/  WidgetKit extension
ExpenseOSTests/   Unit tests
appwrite/         Appwrite Functions (Plaid link/exchange, compute-dashboard) + docs
appwrite.json     Appwrite project, collections, and function declarations
openspec/         Specs and change proposals
docs/             Architecture, scoring, flow references
```

## Docs

[Tech Stack](./TECHSTACK.md) · [Vision](./VISION.md) · [Roadmap](./ROADMAP.md)

[Architecture](./docs/architecture.md) · [Flow Deck](./docs/flowdeck.md) · [Scoring](./docs/scoring.md) · [OpenAPI](./docs/spec/openapi.yaml)

## Dev tunnel

`scripts/run-dev-tunnel.sh` — temporary HTTPS tunnel for local Plaid work. See [usage](./docs/dev-tunnel.md).
