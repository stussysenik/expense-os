# Tasks — Migrate backend to Appwrite

## 1. Purge Convex + JS toolchain
- [x] 1.1 Confirm `convex/` is deleted from the tree and remove any stray `.convex/` runtime dir
- [x] 1.2 Rewrite root `package.json`: drop `convex`, `convex-test`, `@edge-runtime/vm`, `convex:dev`; scope `test` to the functions vitest
- [x] 1.3 Delete `node_modules/` and `pnpm-lock.yaml`; reinstall clean (semantic-release + vitest only); refresh `pnpm-workspace.yaml` note
- [x] 1.4 Update `README.md`, `TECHSTACK.md`, and `openspec/project.md` Tech Stack/Testing sections from Convex → Appwrite
- [x] 1.5 Verify: no `convex` reference remains in active code/config (only deep docs + openspec archives)

## 2. Fix client ↔ Function auth wiring (correctness)
- [x] 2.1 `AppwriteDebtSummaryService`: take a `Sendable` `AppwriteFunctionClient` + `functionID`; execute via the session-authenticated executions endpoint; parse `responseBody`
- [x] 2.2 `AppwritePlaidController`: route create-link-token + exchange through the same `AppwriteFunctionClient`
- [x] 2.3 Remove `AppConfig.appwriteFunctionURL` + `defaultAppwriteFunctionBase`; remove misleading `AppwriteAuthModel.sessionToken`
- [x] 2.4 Wire `AppwriteExperienceView.setupSession` to build the function client from `AppConfig` + the Keychain session secret
- [x] 2.5 Verify: `flowdeck build --simulator` succeeds (app + Appwrite SDK compile green)

## 3. Real dashboard rollup
- [x] 3.1 Extract pure `computeRollup(accounts, now, institutionCount)` in `compute-dashboard/src/rollup.ts`; make `index.ts` a thin adapter
- [x] 3.2 Implement total owed, 7/30-day due windows (from `minimumDue` + `nextPaymentDueDate`), `nextDueDate`, per-institution grouping, debt-only filter
- [x] 3.3 Persist Plaid Liabilities fields (`last_statement_balance`, `minimum_payment_amount`, `next_payment_due_date`, `is_overdue`) in `plaid-exchange-public-token` and the `accounts` collection
- [x] 3.4 Add `compute-dashboard/src/rollup.test.ts` (vitest) covering total, windows, next due date, empty state
- [x] 3.5 Verify: `pnpm test` (vitest) passes green (5/5)

## 4. Config + deploy scaffolding
- [x] 4.1 Make `AppConfig.appwriteProjectID` an override (env/arg/defaults) with a marked placeholder default; keep endpoint + function-ID constants
- [x] 4.2 Add `APPWRITE_*` and `PLAID_ENV` keys to `.env.local`; drop dead Convex block
- [x] 4.3 Author `appwrite.json` declaring project, `plaid_items` + `accounts` collections (attributes + `by_user` index), and the three Functions
- [x] 4.4 Add `scripts/deploy-appwrite.sh` wrapping `appwrite push` + per-function variable creation; add per-function `tsconfig.json` + build script (verified `tsc` green on compute-dashboard)
- [x] 4.5 Update `appwrite/README.md` deploy steps to the `appwrite.json` + `appwrite push` flow

## 5. Owner-run deploy (documented, executed by owner)
- [ ] 5.1 Install CLI: `brew install appwrite-cli`; `appwrite login`
- [ ] 5.2 `appwrite push` collections + functions; set Plaid + API-key variables
- [ ] 5.3 Set the real project id via `EXPENSEOS_APPWRITE_PROJECT_ID` / launch arg
- [ ] 5.4 Verify end-to-end: launch iOS, sign up, run Plaid Link (sandbox), dashboard shows the computed owed-now number

## 6. Validation + close-out
- [x] 6.1 `openspec validate migrate-backend-to-appwrite --strict --no-interactive` passes
- [x] 6.2 `flowdeck build` green; vitest green (5/5); `tsc` green (compute-dashboard). iOS tests 3/4 pass — the 1 failure (`DashboardLedgerUITests`) is pre-existing: it expects the mock dashboard on launch but the WIP auth gate now shows sign-in first. Needs a UITest launch-arg to seed a signed-in mock session (separate task, not this migration's code).
- [x] 6.3 Update memory: Convex → Appwrite pivot; supersede Convex memories
