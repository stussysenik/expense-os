# Project Context

## Purpose
ExpenseOS is a native iOS finance dashboard whose north star is: show one exact number for what the user owes now, make the per-card breakdown obvious, and let the user see every upcoming payment ahead of schedule so they never miss one. It is intended for eventual public release.

Explicitly NOT: a generic budgeting app, a bureau credit-score simulator, or a bank-aggregation demo without a coherent ledger model.

## Tech Stack
- **iOS app:** SwiftUI, The Composable Architecture (TCA) for state management. WidgetKit extension. Shared `ExpenseOSCore` Swift package owns domain models.
- **Backend:** Convex is the primary backend for app data, vector search (ML/AI scaling), and Plaid orchestration. Auth is handled by Convex Auth (Clerk/Apple).
- **Data provider:** Plaid (sandbox today; Limited + Full Production requested 2026-04-06).

## Project Conventions

### Code Style
- Swift: Strict adherence to TCA patterns. UI is a pure projection of `State`. Actions trigger `Reducers`. Side effects are managed via `Dependencies`.
- TypeScript/Convex: small, typed functions; validators on every public function.

### Architecture
- Data-oriented, immutable designs. 
- Single Backend Policy: No Express/Fastify node servers. Convex is the sole infrastructure.
- Auth Policy: Do not reinvent security. Delegate 2FA and JWT issuance to established identity providers (Clerk) via Convex.

### Testing
- iOS: Point-Free's `TestStore` for exhaustive reducer testing. Snapshot testing for UI.
- Backend: Vitest for Convex functions. Maestro for mobile E2E.

### Git
- Atomic commits; conventional-commit style messages. PRs off `main`.
