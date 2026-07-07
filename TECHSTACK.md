# Tech Stack

## Table of Contents

- [Frontend](#frontend)
- [Shared Core](#shared-core)
- [Backend](#backend)
- [Integration](#integration)

## Frontend

- Native iOS app in SwiftUI.
- **Architecture Standard: The Composable Architecture (TCA)** by Point-Free. Strict Unidirectional Data Flow. All side effects are explicit and testable.
- WidgetKit extension for glanceable updates.

## Shared Core

- `ExpenseOSCore` owns the domain models and debt projection logic.
- Managed entirely via TCA Reducers and pure functions.

## Backend (Appwrite Cloud — secure finance hub)

- Appwrite Cloud is the ONLY backend: a Database with per-user collections and three
  Node (TypeScript) Functions, addressed from iOS through the first-party Appwrite
  Swift SDK. Every Function scopes its reads/writes to the `x-appwrite-user-id`
  Appwrite injects on authenticated executions.
- **Authentication:** the Appwrite Account API — native email/password, TOTP MFA, and
  password recovery. No third-party identity provider; the session secret lives in the
  iOS Keychain.
- Plaid is reached from `plaid-*` Functions using server-only secrets; access tokens
  are stored in the `plaid_items` collection behind the server API key.
- `compute-dashboard` projects linked accounts + Plaid Liabilities into the debt
  snapshot (owed-now, 7/30-day due windows, next due date, internal debt-pressure).
- Vitest covers the `compute-dashboard` rollup math only; the Plaid glue Functions are
  deploy-and-verify. `tsc` builds each Function to `dist/index.js`.

## Integration

- Plaid Link for bank and card connection; the iOS connect flow invokes the Appwrite
  Functions via `Functions.createExecution` (session-authenticated).
- `compute-dashboard` unifies debt into one snapshot the client polls once a minute.
- A mock Plaid gateway returns deterministic data when no credentials are configured.
