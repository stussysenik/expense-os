# ExpenseOS Architecture

> **Current architecture (2026 — secure finance hub).** The production backend is **Convex** (`convex/`), not Fastify. The connector-first principles below still hold; only the runtime changed. On Convex:
> - **Auth + 2FA** — hashed opaque session tokens, PBKDF2 password hashing, TOTP second factor + recovery codes, per-account lockout, and aal2 gating on every financial query/action.
> - **Plaid** — reached from Convex V8 actions via `fetch`; access tokens are AES-256-GCM envelope-encrypted at rest and decrypted only transiently. The iOS connect flow calls `plaid:createLinkToken` / `plaid:exchangePublicToken`.
> - **Sync + projection** — incremental `/transactions/sync` (per-item cursor, 24-month retention) driven by signature-verified Plaid webhooks; the reactive `dashboard:snapshot` query unifies debt + spend + the derived Debt Pressure score, and `payments:plan` projects the payment plan.
> - **Fastify** (`backend/`) is retired from production data paths and kept only as an optional local Plaid sandbox harness.
>
> The remainder of this document describes the original connector-first design and the still-current domain/projection model. See [`openspec/changes/build-secure-finance-hub/`](../openspec/changes/build-secure-finance-hub/) for the Convex migration's design and tasks.

## Decision

Build `ExpenseOS` as a native SwiftUI + WidgetKit client on top of a connector-first backend:

- iOS client and widget only render a normalized debt snapshot
- backend owns bank linking, sync, reconciliation, and projections
- US v1 uses Plaid as the primary connector
- data model keeps connectors abstract so EU adapters can be added later

## Sacred output

The sacred output is one number: `total_owed_now`.

V1 definition:

- sum of current balances for open revolving and charge accounts
- plus payoff/current balance for installment debts when surfaced by the provider
- never inferred from SSN or credit-bureau data in v1

The dashboard and widget must read the same computed snapshot so the number cannot drift between surfaces.

## Why Plaid first

Plaid is the best v1 fit for the live total, not because it is perfect, but because its balance refresh model best matches the product.

- Plaid says `/accounts/balance/get` forces a fresh balance refresh rather than using cached balances, with latency typically under 10 seconds and sometimes 30+ seconds.
- Plaid says `/liabilities/get` returns due dates and other liability details, but that data is refreshed approximately once per day.
- Plaid’s public institution pages for American Express and Bank of America currently show `Balance` and `Transactions` support. They do not publicly list `Liabilities` on those pages, so minimum-due and due-date coverage still needs production validation per institution before launch.
- Plaid Link on iOS requires Universal Links for OAuth redirects, which fits a real native app flow cleanly.
- For breadth, Link token creation should request `transactions` broadly and `liabilities` as `required_if_supported_products`, so institutions without liabilities coverage are not excluded from the linking surface.
- Multi-Item Link should wait until the backend handles the newer Plaid session-completion token flow cleanly. Until then, repeated single-item Link sessions are safer.

## Why not MX as primary

MX exposes rich account fields in its docs, including due-date and minimum-payment style fields. The problem is freshness.

- MX says background aggregation runs approximately every 24 hours.
- MX also says you cannot run another aggregation within 3 hours of a successful aggregation.

That makes MX weaker for the sacred live number, even if it can be useful later as a fallback or coverage expansion layer.

## Backend choice

Use a small TypeScript backend with Postgres as the source of truth.

Recommended stack:

- API + webhook service: Fastify on Railway/Fly/Render
- database: Postgres
- jobs: `pg-boss` on the same Postgres cluster
- bank connectivity: Plaid
- live delivery: WebSocket or Server-Sent Events to the app
- widget wake-up: silent APNs push after snapshot changes

Why this stack:

- Plaid’s strongest SDK and integration examples are mature in Node/TypeScript
- Postgres gives long-term auditability and straightforward projection tables
- `pg-boss` keeps the first version to one durable datastore instead of adding Redis too early
- WebSocket/SSE is enough for the app; WidgetKit does not need a persistent socket

## Backend data model

Core tables:

- `users`
- `provider_items`
- `institutions`
- `accounts`
- `account_obligations`
- `transactions_cursor`
- `sync_events`
- `debt_snapshots`

Important fields:

- `provider_items.provider_name`
- `provider_items.provider_item_id`
- `accounts.provider_account_id`
- `accounts.account_kind`
- `accounts.current_balance`
- `accounts.credit_limit`
- `account_obligations.minimum_due`
- `account_obligations.due_date`
- `debt_snapshots.total_owed_now`
- `debt_snapshots.due_within_7d`
- `debt_snapshots.due_within_30d`

## Realtime flow

1. App authenticates with your backend.
2. App asks backend for a Plaid Link token.
3. User links an institution in Plaid Link and can repeat the flow for additional institutions.
4. Backend exchanges the public token and stores the Item.
5. Backend immediately calls `/accounts/balance/get` for fresh balances.
6. Backend calls `/liabilities/get` for due dates and minimums when available.
7. Backend projects a normalized debt snapshot into Postgres.
8. Backend pushes the updated snapshot to the app over WebSocket/SSE.
9. Backend sends a silent push so the app can refresh the App Group cache for the widget.
10. Widget renders the cached snapshot.

## SSN stance

Do not make SSN the primary identity or join key.

Reasons:

- bank aggregation for Wells Fargo, Bank of America, and Amex does not require collecting SSN in the normal Plaid Link flow
- storing SSN would raise the security and compliance cost immediately
- SSN does not solve live balance freshness

If you later want debt discovery through bureau data, add it as a separate consented subsystem with tokenization or vendor vaulting. Do not let it leak into the core debt rollup path.

## Bilt note

This matters because your prompt grouped Bilt with Wells Fargo.

As of February 7, 2026, Bilt’s new card program went live and the old Wells Fargo Bilt Mastercard was retired after February 6, 2026 according to Bilt’s support and newsroom pages. That means the product should model `Bilt` as its own institution/issuer surface instead of hard-coding it as a Wells Fargo card forever.

## EU path

Do not unify the US and EU with one connector assumption.

Instead:

- define a `ProviderAdapter` contract in the backend
- ship `PlaidAdapter` first for the US
- add `TinkAdapter` or `TrueLayerAdapter` later for EU open banking markets
- normalize everything into the same internal `accounts` and `account_obligations` tables

## Open risks

- Public Plaid institution pages are not enough to prove full liabilities coverage for every target issuer.
- Charge cards and hybrid card programs may expose due details differently across providers.
- Widget freshness depends on background execution and silent push delivery, so the widget should always show freshness metadata.
- One-session multi-bank linking should not be enabled until the backend supports Plaid’s session-completion token handling path.

## Sources

- Plaid Balance docs: https://plaid.com/docs/api/products/balance/
- Plaid Liabilities docs: https://plaid.com/docs/api/products/liabilities/
- Plaid Link iOS docs: https://plaid.com/docs/link/ios/
- Plaid American Express institution page: https://plaid.com/institutions/american-express/
- Plaid Bank of America institution page: https://plaid.com/institutions/bank-of-america/
- MX Account Aggregation docs: https://docs.mx.com/products/connectivity/account-aggregation/
- Bilt Card 2.0 transition support article: https://support.biltrewards.com/hc/en-us/articles/40834037331085-Bilt-Card-2-0-Transition
- Bilt Card 2.0 newsroom page: https://newsroom.biltrewards.com/meetbiltcard2.0
