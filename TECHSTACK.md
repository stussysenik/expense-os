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

## Backend (Convex — secure finance hub)

- Convex (TypeScript) is the ONLY production backend: typed queries/mutations/actions with a reactive Swift client and per-document access control.
- Vector search via Convex for future ML/AI embeddings.
- **Authentication:** Convex Auth + Clerk (or Apple Sign In) handles all identity, session management, and 2FA. No custom crypto or hash handling.
- Plaid is reached from Convex V8 actions via `fetch`; access tokens are AES-256-GCM envelope-encrypted at rest.
- Incremental `/transactions/sync` with per-item cursor + 24-month retention; signed Plaid webhooks drive background re-sync.
- Vitest (`convex-test`) for backend tests; `convex codegen` + `tsc` for the typed surface.

## Integration

- Plaid Link for bank and card connection; the iOS connect flow calls Convex actions.
- One reactive `dashboard:snapshot` query unifies debt + spend.
- A mock Plaid gateway returns deterministic data when no credentials are configured.
