## Why

ExpenseOS today shows what a user *owes* (balances + liabilities) but has no authenticated accounts, no view of actual *spend* (Plaid Transactions are never pulled), and no forward-looking way to guarantee a payment is never missed. The product goal — "see every upcoming payment ahead of schedule, all centralized, so I never miss a payment" — requires real per-user data behind real authentication. This change establishes a secure, multi-tenant foundation and the centralized financial views on top of it, so the app can be released publicly.

## What Changes

- **BREAKING**: Replace the unauthenticated `userId`-in-body model with authenticated accounts. Every data path becomes scoped to the signed-in user; anonymous access is removed.
- Adopt **Convex** as the primary backend for app data, authentication, and Plaid orchestration. The iOS app reads via the Convex Swift client. The existing Fastify Plaid code becomes the reference implementation to port into Convex actions.
- Add **email + password authentication** (first factor) with secure sessions and account lifecycle (sign-up, sign-in, sign-out, password reset).
- Add **TOTP two-factor authentication** (second factor) with authenticator-app enrollment, verification at sign-in, and one-time recovery codes — the project's first 2FA implementation.
- Pull **Plaid Transactions** for the first time and aggregate **credit-card spend** (per card, per period) alongside existing balances/liabilities; surface a derived **financial-health score** (internally computed, NOT a bureau FICO).
- Add a **forward-looking payment plan**: a centralized, list-based view of every upcoming statement/minimum due across all cards, ordered by date, with "ahead of schedule" projection so no payment is missed.
- Encrypt Plaid access tokens at rest (app-side envelope encryption before they reach any Convex table) and run all Plaid calls inside Convex Node actions — honoring the security commitments made to Plaid.

## Capabilities

### New Capabilities
- `convex-backend`: Convex as the primary backend — schema, per-user data scoping, Plaid orchestration in Node actions, and encrypted-at-rest access-token storage.
- `account-auth`: Email + password accounts, secure sessions, and account lifecycle (sign-up, sign-in, sign-out, password reset).
- `two-factor-auth`: TOTP second factor — enrollment, sign-in verification, and recovery codes.
- `financial-data-sync`: Syncing Plaid transactions/balances/liabilities per user, credit-card spend aggregation, and the derived financial-health score.
- `payment-planning`: Centralized forward-looking payment calendar across all cards with never-miss projection and list-based presentation.

### Modified Capabilities
<!-- None: openspec/specs/ is empty; this is the first set of specs for the project. -->

## Impact

- **New backend (Convex):** `convex/` schema + auth + queries/mutations/actions; supersedes the Fastify app for production data paths. Existing `backend/src/services/plaid/*` is ported, not extended.
- **Plaid:** first use of the Transactions product; existing Balance/Liabilities/Item flows move into Convex actions. Webhook handler graduates from stub to real sync trigger.
- **iOS:** new auth + 2FA flows; new Convex Swift client data layer alongside/over `BackendDebtSummaryService`; new spend and payment-plan views in `ExpenseOS/Features`. Domain models in `ExpenseOSCore` extended for spend + payment schedule.
- **Security/compliance:** delivers AES-256-at-rest for tokens, TLS in transit, per-user isolation, and user-initiated deletion — prerequisites for the pending Plaid production approval.
- **Out of scope (noted for later):** real bureau credit score integration (needs a non-Plaid provider; conflicts with current VISION), Investments/Income/Statements products, Android.
