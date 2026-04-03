# ExpenseOS Flow Deck

## Product flow

1. Connect bank/card accounts.
2. Normalize account balances and due obligations.
3. Project one debt snapshot.
4. Push the snapshot to the app.
5. Cache the same snapshot for the widget.

## Snapshot projection

Execution bullets:

- read all connected debt accounts
- ignore non-debt accounts for the sacred total
- sum `current_balance` into `total_owed_now`
- sum `minimum_due` values whose due dates fall in the next 7 days
- sum `minimum_due` values whose due dates fall in the next 30 days
- compute the next due date across all obligations
- compute freshness from the oldest institution refresh and any reauth-required state

## Sync lanes

Live lane:

- app open
- pull to refresh
- user adds a new institution
- provider webhook suggests new activity

Slow lane:

- daily liability refresh
- reconciliation
- stale-connection recovery

## Failure behavior

- if one institution is stale, keep the last good snapshot but mark freshness as degraded
- if one institution needs reauth, keep it in the rollup only until its freshness window expires
- if widget refresh fails, widget still renders the last cached snapshot with freshness metadata

## UX rules

- always show the total owed first
- always show freshness near the total
- never hide when data is stale
- never pretend due dates are real-time when only balances are real-time
