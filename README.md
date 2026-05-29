# ExpenseOS

One exact number — every card, every due date, always current.

---

SwiftUI debt dashboard. Shows the total you owe, which cards hold it, when each is due, and how fresh the data is. One screen. One snapshot. No navigation required.

## What it is

- **App** — SwiftUI ledger with totals, card names, due dates, and balances
- **Widget** — same snapshot, at a glance
- **Core** — shared domain models in `ExpenseOSCore`
- **Backend** — TypeScript API for Plaid integration and snapshot projection

US-first via Plaid. Live data when linked, mock data until then.

## Status

**Working** — ledger dashboard, widget, Plaid link flow, server-side token management, persistent storage (PostgreSQL + Drizzle ORM), 9 backend API endpoints, webhook classification, update-mode re-auth, 39 passing tests

**In progress** (`feat/plaid-live-auth`) — Plaid development mode approved for real bank testing. Gateway fully functional against sandbox. Awaiting: development secret for real banks, OAuth redirect URI registration, iOS→backend Link wiring

**Blocked** — Full Production access for OAuth institutions (Chase, BofA, Wells Fargo) pending Plaid approval. Security questionnaire submitted 2026-04-06.

## Run

```sh
xcodegen generate
```

```sh
xcodebuild -project ExpenseOS.xcodeproj -scheme ExpenseOS \
  -destination 'platform=iOS Simulator,name=iPhone 16 Pro' \
  CODE_SIGNING_ALLOWED=NO build
```

```sh
xcodebuild -project ExpenseOS.xcodeproj -scheme ExpenseOS \
  -destination 'platform=iOS Simulator,name=iPhone 16 Pro' \
  CODE_SIGNING_ALLOWED=NO test
```

```sh
cd backend && npm install && npm run dev
```

Plaid credentials go in `.env.local` at the repo root.
Required: `PLAID_CLIENT_ID`, `PLAID_SECRET`.
Set `PLAID_ENV` to `sandbox` (default), or `production` for real bank connections.
Optional: `PLAID_REDIRECT_URI`, `PLAID_WEBHOOK_URL`, `DATABASE_URL`.

## Structure

```
ExpenseOS/        App and SwiftUI views
ExpenseOSCore/    Domain models, projection, services
ExpenseOSWidget/  WidgetKit extension
ExpenseOSTests/   Unit tests
backend/          Fastify API, Plaid routes, snapshot store
docs/             Architecture, scoring, flow references
```

## Docs

[Tech Stack](./TECHSTACK.md) · [Vision](./VISION.md) · [Roadmap](./ROADMAP.md)

[Architecture](./docs/architecture.md) · [Flow Deck](./docs/flowdeck.md) · [Scoring](./docs/scoring.md) · [OpenAPI](./docs/spec/openapi.yaml)

## Dev tunnel

`scripts/run-dev-tunnel.sh` — temporary HTTPS tunnel for local Plaid work. See [usage](./docs/dev-tunnel.md).
