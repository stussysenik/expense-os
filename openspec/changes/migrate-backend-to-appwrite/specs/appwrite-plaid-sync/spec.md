## ADDED Requirements

### Requirement: Plaid link handshake via Functions
The client SHALL obtain a Plaid Link token and exchange the resulting public token
through Appwrite Functions invoked over the authenticated SDK, so the caller's
identity is injected server-side and Plaid secrets stay on the server.

#### Scenario: Link token requested for the caller
- **WHEN** the client invokes `plaid-create-link-token`
- **THEN** the Function creates a Plaid Link token bound to the caller's `x-appwrite-user-id` and returns only the `linkToken`

#### Scenario: Public token exchange persists accounts
- **WHEN** the client sends a Plaid `publicToken` to `plaid-exchange-public-token`
- **THEN** the Function exchanges it for an access token, stores the `plaid_items` record, and writes one `accounts` document per Plaid account owned by the caller

### Requirement: Function calls carry the user session
The iOS client SHALL invoke every Function through `Functions.createExecution` on an
authenticated `Client`, never a raw HTTP request, so Appwrite injects
`x-appwrite-user-id`.

#### Scenario: Unauthenticated raw call is not used
- **WHEN** the client requests the dashboard snapshot
- **THEN** it uses `createExecution` on the session-bound client, and no `Authorization: Bearer` raw POST to a function URL is made

### Requirement: Dashboard snapshot projects the debt rollup
The `compute-dashboard` Function SHALL project the caller's linked accounts into a
`DebtSnapshot` containing the current total owed, 7-day and 30-day due windows, the
next due date, per-institution grouping, and an internal (non-bureau) debt-pressure
score.

#### Scenario: Total owed reflects balances
- **WHEN** the caller has linked accounts with current balances
- **THEN** `rollup.totalOwedNow` equals the sum of those balances in the account currency

#### Scenario: Due windows reflect payment due dates
- **WHEN** an account has a minimum payment due within 7 days
- **THEN** that minimum is included in `dueWithinSevenDays` and in `dueWithinThirtyDays`, and `nextDueDate` is no later than that account's due date

#### Scenario: Empty state is explicit
- **WHEN** the caller has no linked accounts
- **THEN** the snapshot returns zeroed rollup totals and a `stale`/empty freshness status rather than an error

### Requirement: Rollup math is unit-tested
The `compute-dashboard` rollup projection SHALL be an extracted pure function covered
by a vitest suite; the rest of the JS backend requires no unit tests.

#### Scenario: Rollup regression is caught
- **WHEN** the vitest suite for `computeRollup` runs
- **THEN** it verifies total owed, 7/30-day windows, and next due date against fixed account fixtures, and fails on an arithmetic regression
