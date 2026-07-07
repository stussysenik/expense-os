# Appwrite Backend — ExpenseOS

Appwrite Cloud is the sole backend: Account auth (email/password + TOTP MFA +
recovery), a Database, and three Node Functions. Everything is declared in the
repo-root [`appwrite.json`](../appwrite.json) so it deploys with `appwrite push`.

## Database (`main`)

| Collection | Key attributes | Index |
|---|---|---|
| `plaid_items` | `userId`, `itemId`, `accessToken`, `institutionId`, `institutionName`, `status`, `createdAt` | `by_user` (userId) |
| `accounts` | `userId`, `plaidItemId`, `accountId`, `name`, `type`, `currentBalance`, `creditLimit`, `lastStatementBalance`, `minimumPayment`, `nextPaymentDueDate`, `isOverdue` | `by_user` (userId) |

The Liabilities fields (`lastStatementBalance`, `minimumPayment`,
`nextPaymentDueDate`, `isOverdue`) are what drive the dashboard's 7/30-day due
windows and next-due date.

## Functions

| ID | Trigger | Runtime | Variables |
|---|---|---|---|
| `plaid-create-link-token` | user execution | node-20.0 | `PLAID_CLIENT_ID`, `PLAID_SECRET`, `PLAID_ENV` |
| `plaid-exchange-public-token` | user execution | node-20.0 | + `APPWRITE_*` |
| `compute-dashboard` | user execution | node-20.0 | `APPWRITE_*` |

Each function is TypeScript, built with `tsc` (`npm install && npm run build` →
`dist/index.js`) by Appwrite at deploy time. Functions authenticate the caller via
the `x-appwrite-user-id` header Appwrite injects on authenticated SDK/REST
executions, and scope every query to that user.

All functions need `APPWRITE_ENDPOINT`, `APPWRITE_PROJECT_ID`, `APPWRITE_API_KEY`
(scopes: `databases.read`, `databases.write`, `users.read`), and
`APPWRITE_DATABASE_ID`.

## Deploy

```bash
brew install appwrite-cli
appwrite login                 # interactive — one time
appwrite init project          # or link this directory to an existing project,
                               # then set projectId in appwrite.json + .env.local

# Fill in APPWRITE_* + PLAID_* in .env.local, then:
./scripts/deploy-appwrite.sh   # pushes collections + functions, sets variables
```

Point the iOS app at the project (no code change) with a launch arg or env var:

```
-ExpenseOSAppwriteProjectID "<your-project-id>"
# or  EXPENSEOS_APPWRITE_PROJECT_ID=<your-project-id>
```

## Tests

The dashboard rollup math (the owed-now number + due windows) is unit-tested from the
repo root with vitest:

```bash
pnpm test   # runs appwrite/functions/compute-dashboard/src/rollup.test.ts
```

The Plaid glue functions have no unit tests — verify them via
`appwrite functions create-execution` or the end-to-end iOS Link flow.
