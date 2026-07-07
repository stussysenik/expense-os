# Design — Migrate backend to Appwrite

## Context

The WIP commits already sketched the Appwrite migration (Swift models, three TS
functions, SDK in `project.yml`) but left three load-bearing gaps: broken client↔
function auth wiring, a stubbed `compute-dashboard`, and placeholder config. This
document fixes the architecture before implementation.

## Decision 1 — Function auth goes through the Appwrite SDK, not raw HTTP

**Problem.** The WIP `AppwriteDebtSummaryService` POSTs directly to a function URL with
`Authorization: Bearer <sessionToken>`, where `sessionToken` is actually the *userId*.
The functions read `req.headers['x-appwrite-user-id']`. Appwrite only injects that
header when a function is invoked through an **authenticated SDK execution** — a raw
`URLSession` POST carries no session, so every call is unauthorized.

**Decision.** The iOS client owns one authenticated `Appwrite.Client` (session secret
set via `client.setSession`). Function calls go through `Functions(client)
.createExecution(functionId:body:...)`. Appwrite then injects `x-appwrite-user-id`
(and `x-appwrite-user-jwt`) into the function request, which the functions already
trust. The client parses `execution.responseBody` (JSON string) into the DTO.

**Consequences.**
- `AppwriteDebtSummaryService.init` takes the `Client` (or a `Functions` handle) +
  a `functionId`, not a `sessionToken` + `URL`.
- `AppConfig.appwriteFunctionURL(...)` and `defaultAppwriteFunctionBase` become dead
  code — the SDK owns routing. They are removed.
- `AppwriteAuthModel` exposes its authenticated `client` so downstream services reuse
  the same session (it already stores `let client: Client`). The misleading
  `sessionToken` computed property (returns userId) is removed.
- Polling: `streamSummary()` keeps its 60s `Task.sleep` loop but calls
  `createExecution` each tick. Appwrite has Realtime, but polling is sufficient for a
  once-a-minute debt snapshot and avoids a socket dependency (KISS).

## Decision 2 — `compute-dashboard` computes the real rollup server-side

**Problem.** The stub sums `currentBalance` only; due windows are always 0, next due
date null, one hard-coded institution, no Liabilities data.

**Decision.** `plaid-create-link-token` already requests `Products.Liabilities`.
`plaid-exchange-public-token` persists `accounts` (balances + credit limit). We extend
persistence to store the Liabilities fields Plaid returns for credit cards
(`last_statement_balance`, `minimum_payment_amount`, `next_payment_due_date`,
`is_overdue`) on the `accounts` document, then `compute-dashboard` projects them:

- `totalOwedNow` = Σ `currentBalance` over debt accounts.
- `dueWithinSevenDays` / `dueWithinThirtyDays` = Σ `minimumDue` for accounts whose
  `nextPaymentDueDate` falls within 7 / 30 days of now.
- `nextDueDate` = min `nextPaymentDueDate` across accounts.
- One institution grouping per `plaid_items` row (institution id/name), not a single
  hard-coded blob.
- `debt_pressure` score stays an internal, clearly-labeled non-bureau rollup.

The projection math is the product's north-star number, so it is the one piece that
gets a unit test (see Decision 3).

**Why server-side and not in `ExpenseOSCore`?** The Swift core owns *domain models*;
the snapshot must be computable without a live client (future widget/cron refresh) and
must not require shipping Plaid field mapping to the device. The function is the
projection boundary. The client only decodes the DTO.

## Decision 3 — Slim vitest, Convex JS toolchain deleted

**Problem.** `package.json` still declares Convex deps and points `test` at deleted
`convex/*.test.ts`. The repo is not "pure Swift" — the functions are TypeScript — but
two of three are thin glue with no logic worth testing.

**Decision.** Delete `convex`, `convex-test`, `@edge-runtime/vm`, the `convex:dev`
script, `node_modules`, and `pnpm-lock.yaml`. Re-point `vitest` at a single
`appwrite/functions/compute-dashboard/rollup.test.ts` that tests the extracted pure
`computeRollup(accounts, now)` function. The `index.ts` handler stays a thin Appwrite
adapter around that pure function so the test needs no Appwrite/Plaid mocks.

**Rejected:** deleting all JS testing (a regression in the owed-now number is a
direct, silent corruption of the core promise — cheap to guard, expensive to miss);
keeping full Convex tooling (dead weight).

## Decision 4 — Deploy is owner-run; repo ships the scaffolding

I cannot authenticate to the user's Appwrite Cloud. The repo therefore ships an
`appwrite.json` (project + collections + functions declared), a `scripts/deploy-
appwrite.sh` wrapper, and exact env-var commands. The owner runs `appwrite login`,
`appwrite push`, and the `updateVariable` secret commands. `AppConfig.appwriteProjectID`
becomes an override read from env/arg/defaults (like the existing function-base
pattern) with a clearly-marked placeholder default, so no real project id is committed.

## Open risks

- `x-appwrite-user-jwt` verification inside functions is *not* added here; functions
  trust `x-appwrite-user-id` as injected by Appwrite (the platform guarantees it on
  SDK executions). If functions are ever exposed as public HTTP endpoints, they must
  verify the JWT instead. Noted, out of scope for this change.
- Plaid access tokens are stored in the `plaid_items` collection. Appwrite collection-
  level permissions restrict them to the server API key; unlike the Convex design they
  are **not** app-layer AES-encrypted at rest. Flagged as a follow-up hardening change,
  not blocking the migration.
