# Tech Stack

## Table of Contents

- [Frontend](#frontend)
- [Shared Core](#shared-core)
- [Backend](#backend)
- [Integration](#integration)

## Frontend

- Native iOS app in SwiftUI.
- WidgetKit extension for glanceable updates.
- Observation and async/await for state flow.

## Shared Core

- `ExpenseOSCore` owns the domain models and debt projection logic.
- The app and widget both consume the same snapshot shape.

## Backend

- Fastify API in TypeScript.
- Zod for validation.
- Vitest for tests.
- Local `.env.local` support for Plaid sandbox credentials.
- In-memory Plaid Item storage for local development until persistent storage lands.

## Integration

- Plaid Link for bank and card connection.
- Snapshot endpoint for app and widget reads.
- Plaid access tokens are retained only on the backend after exchange.
- Live Plaid-backed snapshots override mock data when a user has linked Items.
- Mock mode remains the default unless live backend mode is explicitly enabled.
