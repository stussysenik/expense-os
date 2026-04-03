# ExpenseOS

Native SwiftUI debt dashboard for one job: show the exact amount owed now, who it belongs to, when it is due, and how fresh the data is.

## Table of Contents

- [Overview](#overview)
- [Current Status](#current-status)
- [Getting Started](#getting-started)
- [Project Layout](#project-layout)
- [Docs](#docs)
- [Dev Tunnel](#dev-tunnel)

## Overview

ExpenseOS is built around a single ledger-first experience:

- `ExpenseOS` iOS app in SwiftUI
- `WidgetKit` extension for the same snapshot
- shared domain logic in `ExpenseOSCore`
- TypeScript backend for provider integration and snapshot projection
- Plaid-first US integration path

## Current Status

- The app renders a minimalist ledger dashboard with the exact card names, due dates, statement balances, and totals surfaced prominently.
- The widget reads the same shared snapshot as the app.
- The backend exposes Plaid token and snapshot routes, stores linked Plaid Items in memory for local development, and prefers live Plaid-backed card data over mock data once a user links an Item.
- Plaid access tokens stay server-side; the app only receives link and exchange metadata.
- Live Plaid sign-in is wired for the native app path, but OAuth institutions, persistent item storage, and webhook-driven refresh are still in progress.

## Getting Started

Generate the Xcode project:

```bash
xcodegen generate
```

Build the app:

```bash
xcodebuild -project ExpenseOS.xcodeproj -scheme ExpenseOS -destination 'platform=iOS Simulator,name=iPhone 16 Pro' CODE_SIGNING_ALLOWED=NO build
```

Run tests:

```bash
xcodebuild -project ExpenseOS.xcodeproj -scheme ExpenseOS -destination 'platform=iOS Simulator,name=iPhone 16 Pro' CODE_SIGNING_ALLOWED=NO test
```

Run the backend:

```bash
cd backend
npm install
npm run dev
```

For local Plaid development, put your credentials in the repository root `.env.local`.
Use `PLAID_CLIENT_ID` and `PLAID_SANDBOX_SECRET` for sandbox work. `PLAID_REDIRECT_URI` and `PLAID_WEBHOOK_URL` are optional until you are testing OAuth Link or webhook-driven flows.

## Project Layout

- `ExpenseOS/` app entrypoint and SwiftUI feature views
- `ExpenseOSCore/` shared domain models, projection logic, and services
- `ExpenseOSWidget/` WidgetKit extension
- `ExpenseOSTests/` unit tests and smoke flows
- `backend/` Fastify API, Plaid routes, and snapshot store
- `docs/` architecture, scoring, and flow references

## Docs

- [Tech Stack](./TECHSTACK.md)
- [Vision](./VISION.md)
- [Roadmap](./ROADMAP.md)
- [Architecture](./docs/architecture.md)
- [Flow Deck](./docs/flowdeck.md)
- [Scoring](./docs/scoring.md)
- [OpenAPI](./docs/spec/openapi.yaml)

## Dev Tunnel

Use `scripts/run-dev-tunnel.sh` to create a temporary HTTPS tunnel for local Plaid development. It prints the tunnel-derived values for `EXPENSEOS_API_BASE_URL`, `PLAID_REDIRECT_URI`, and `PLAID_WEBHOOK_URL`, and can also write them to a file.

See [Dev Tunnel](./docs/dev-tunnel.md) for usage.
