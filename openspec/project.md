# Project Context

## Purpose
ExpenseOS is a native iOS finance dashboard whose north star is: show one exact number for what the user owes now, make the per-card breakdown obvious, and let the user see every upcoming payment ahead of schedule so they never miss one. It is intended for eventual public release.

Explicitly NOT: a generic budgeting app, a bureau credit-score simulator, or a bank-aggregation demo without a coherent ledger model.

## Tech Stack
- **iOS app:** SwiftUI, The Composable Architecture (TCA) for state management. WidgetKit extension. Shared `ExpenseOSCore` Swift package owns domain models.
- **Backend:** Appwrite Cloud is the sole backend for app data and Plaid orchestration (Database + Node Functions). Auth is handled by the Appwrite Account API (email/password, TOTP MFA, recovery) — no third-party identity provider.
- **Data provider:** Plaid (sandbox today; Limited + Full Production requested 2026-04-06).

## Project Conventions

### Code Style
- Swift: Strict adherence to TCA patterns. UI is a pure projection of `State`. Actions trigger `Reducers`. Side effects are managed via `Dependencies`.
- TypeScript/Appwrite Functions: small, typed handlers; scope every query by `x-appwrite-user-id`.

### Architecture
- Data-oriented, immutable designs. 
- Single Backend Policy: No Express/Fastify node servers. Appwrite Cloud is the sole infrastructure.
- Auth Policy: Do not reinvent security. Delegate identity, sessions, and 2FA to the Appwrite Account API.

### Testing
- iOS: Point-Free's `TestStore` for exhaustive reducer testing. Snapshot testing for UI.
- Backend: Vitest for the `compute-dashboard` rollup math. Maestro for mobile E2E.

### Git
- Atomic commits; conventional-commit style messages. PRs off `main`.
