## Why

Convex was adopted as the sole backend (see `build-secure-finance-hub`), but its
first-party mobile story is weak: the reactive Swift client is community-grade, auth
delegation forces a Clerk dependency, and 2FA/session handling on native is awkward.
Appwrite ships a **first-party Swift SDK** with built-in email/password auth, native
MFA (TOTP), password recovery, and server-side Functions — collapsing the auth +
backend stack into one mobile-first platform with no third-party identity provider.

This change makes Appwrite the only backend and removes Convex (and the orphaned JS
test toolchain that shipped with it) entirely.

## What Changes

- Delete the Convex backend (`convex/`) and its JS toolchain leftovers (`convex`,
  `convex-test`, `@edge-runtime/vm`, the `convex:dev` script).
- Adopt **Appwrite Cloud**: Account auth (email/password + TOTP MFA + recovery),
  a Database with `plaid_items` and `accounts` collections, and three Node Functions
  (`plaid-create-link-token`, `plaid-exchange-public-token`, `compute-dashboard`).
- Route the iOS client through the **Appwrite Swift SDK** for both auth and function
  execution, so `x-appwrite-user-id` is carried on every call (fixes the WIP's broken
  raw-`URLSession` + `Bearer` wiring that returns 401).
- Flesh out `compute-dashboard` to compute the real debt rollup from Plaid Liabilities
  (total owed, 7/30-day due windows, next due date, minimums) — the product's
  north-star number.
- Keep a **slim vitest scoped to `appwrite/functions`** that unit-tests the
  `compute-dashboard` rollup math only; all other JS testing is removed.
- **BREAKING**: `.env.local`, `AppConfig`, and the Xcode package graph switch from
  Convex to Appwrite; a deployed Appwrite project is now required to run against a
  real backend.

## Capabilities

### New Capabilities
- `appwrite-backend`: Appwrite Cloud as the sole backend — Database collections with
  per-user isolation, Node Functions holding all server-only secrets.
- `appwrite-auth`: Native identity via the Appwrite Account API — email/password,
  TOTP MFA, password recovery, Keychain-persisted session.
- `appwrite-plaid-sync`: Plaid link/exchange orchestrated in Appwrite Functions and a
  `compute-dashboard` function that projects linked accounts into the debt snapshot.

### Modified Capabilities
- None promoted yet (Convex specs were never archived into `openspec/specs/`).

### Removed Capabilities
- `convex-backend`, `convex-auth` (superseded; Convex is deleted).

## Impact

- `ExpenseOS` target depends on the `Appwrite` Swift SDK (already in `project.yml`);
  the Convex client and `convex/` tree are removed.
- `AppwriteDebtSummaryService` and `AppwritePlaidController` call functions through
  the SDK (`Functions.createExecution`) instead of raw HTTP.
- Root JS project shrinks to a single-purpose `appwrite/functions` workspace with one
  vitest suite; `node_modules`, `pnpm-lock.yaml`, and Convex deps are pruned.
- Deploying the backend requires an Appwrite Cloud project, `appwrite login`, and
  Plaid secrets set as Function variables (owner-run; scaffolding provided here).
