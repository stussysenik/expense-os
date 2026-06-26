## ADDED Requirements

### Requirement: Link and sync institutions per user
The system SHALL let an authenticated user link financial institutions via Plaid and SHALL associate every linked item and its accounts with that user. The system SHALL sync balances and liabilities for linked items.

#### Scenario: Linked item scoped to user
- **WHEN** a user completes Plaid Link and the public token is exchanged
- **THEN** the resulting item and accounts are stored under that user and are not visible to any other user

#### Scenario: Balances and liabilities refreshed
- **WHEN** a sync runs for a linked item
- **THEN** current balances, statement balances, minimum due, and due dates are updated for that user's accounts

### Requirement: Transaction sync
The system SHALL pull transactions for linked items using Plaid `/transactions/sync`, persist them per user, and maintain a sync cursor per item so that subsequent syncs fetch only changes. Transaction history SHALL be retained for 24 months.

#### Scenario: Incremental sync
- **WHEN** a sync runs after the initial fetch
- **THEN** only added, modified, and removed transactions since the stored cursor are applied, and the cursor advances

#### Scenario: Webhook triggers sync
- **WHEN** Plaid sends a transactions update webhook for a linked item
- **THEN** the system enqueues a transaction sync for that item

### Requirement: Credit-card spend aggregation
The system SHALL aggregate credit-card spend from synced transactions, computed server-side, broken down per card and per period (statement period and calendar period), excluding payments and transfers from spend totals.

#### Scenario: Spend grouped per card and period
- **WHEN** a client requests spend for a date range
- **THEN** the system returns spend totals per card and per period for that user, with payments and transfers excluded

#### Scenario: Empty range returns zero, not error
- **WHEN** a client requests spend for a range with no transactions
- **THEN** the system returns zeroed totals rather than an error

### Requirement: Derived financial-health score
The system SHALL compute an internally derived financial-health score from the user's real debt, utilization, and payment data using the existing scoring logic. This score SHALL NOT be presented as a bureau credit score (FICO).

#### Scenario: Score recomputed from real data
- **WHEN** a user's synced balances or transactions change
- **THEN** the derived health score is recomputed from the updated data

#### Scenario: Score labeled as derived
- **WHEN** the score is presented to the user
- **THEN** it is labeled as an internal health metric and not as a credit-bureau score

### Requirement: Centralized snapshot for app and widget
The system SHALL expose the user's debt, spend, and score as a single snapshot shape consumable by both the iOS app and the WidgetKit extension, presented as list-based views.

#### Scenario: App and widget consume one shape
- **WHEN** the app or the widget reads the user's financial snapshot
- **THEN** both receive the same snapshot shape covering debt, per-card spend, and the derived score
