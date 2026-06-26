## ADDED Requirements

### Requirement: Forward-looking payment calendar
The system SHALL produce, for an authenticated user, a forward-ordered list of upcoming payment obligations across all linked cards, each entry including the card, amount due (statement balance and minimum due), and due date. The list SHALL be presented as a calm, list-based view.

#### Scenario: Obligations ordered by due date
- **WHEN** a user with multiple linked cards opens the payment plan
- **THEN** all upcoming obligations are listed in ascending due-date order with card, amount due, and due date

#### Scenario: No upcoming obligations
- **WHEN** a user has no upcoming due payments
- **THEN** the payment plan shows an explicit empty state rather than an error

### Requirement: Next-payment focal item
The system SHALL identify a single "next payment" — the soonest upcoming obligation — and expose it as a focal item consistent with the one-big-number product ethos.

#### Scenario: Next payment surfaced
- **WHEN** the payment plan is computed and at least one obligation is upcoming
- **THEN** the soonest obligation is marked as the next payment focal item

### Requirement: Ahead-of-schedule lead time
The system SHALL surface each obligation with lead time before its due date so the user sees it ahead of schedule, and SHALL flag any obligation whose due date is within a configurable near-term window or already overdue.

#### Scenario: Near-term obligation flagged
- **WHEN** an obligation's due date falls within the near-term window
- **THEN** that obligation is flagged as due soon in the payment plan

#### Scenario: Overdue obligation flagged
- **WHEN** an obligation's due date has passed without being cleared
- **THEN** that obligation is flagged as overdue

### Requirement: Plan derives only from synced data
The payment plan SHALL be a pure projection of synced balances, due dates, and minimum due. This change SHALL NOT schedule, initiate, or execute any payment.

#### Scenario: No payment execution
- **WHEN** a user views the payment plan
- **THEN** the system only displays projected obligations and provides no mechanism to move money
