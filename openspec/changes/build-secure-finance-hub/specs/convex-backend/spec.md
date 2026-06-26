## ADDED Requirements

### Requirement: Convex as primary backend
The system SHALL use Convex as the primary backend for application data, authentication, and Plaid orchestration. The iOS client SHALL read application data through authenticated Convex queries.

#### Scenario: Authenticated client reads its own data
- **WHEN** a signed-in client issues a Convex query for its financial data
- **THEN** the query returns only records owned by that authenticated user

#### Scenario: Unauthenticated access is rejected
- **WHEN** a client without a valid session calls any data query or mutation
- **THEN** the call is rejected with an unauthorized error and no data is returned

### Requirement: Per-user data isolation
Every persisted record SHALL be associated with an owning user, and every query and mutation SHALL enforce that the caller may only access records they own.

#### Scenario: Cross-user access is denied
- **WHEN** user A's session attempts to read or mutate a record owned by user B
- **THEN** the operation is denied and the record is neither returned nor modified

### Requirement: Plaid orchestration runs server-side in Node actions
All Plaid API calls SHALL execute inside Convex Node actions using server-only secrets. Plaid secrets and access tokens SHALL never be exposed to or readable by the client.

#### Scenario: Plaid secret never reaches the client
- **WHEN** the client triggers a Plaid-backed operation (link, exchange, sync)
- **THEN** the Plaid client secret and any access token are used only inside the server action and are absent from all client-visible responses

### Requirement: Access tokens encrypted at rest
Plaid access tokens and TOTP secrets SHALL be encrypted with AES-256 envelope encryption before being written to any Convex table. The encryption master key SHALL live in server environment configuration, never in a queryable table, and never be sent to clients. Plaintext SHALL exist only transiently in memory inside a server action.

#### Scenario: Token stored as ciphertext
- **WHEN** an access token is persisted after a public-token exchange
- **THEN** the stored record contains only ciphertext, the wrapped data key, and an IV — never the plaintext token

#### Scenario: Token decrypted only for a Plaid call
- **WHEN** a server action needs an access token to call Plaid
- **THEN** the token is decrypted in memory immediately before the call and is not written back in plaintext or logged

### Requirement: User-initiated data deletion
The system SHALL allow an authenticated user to delete their account and all associated financial data, including calling Plaid `/item/remove` for each linked item, within 24 hours of the request.

#### Scenario: Account deletion removes all data and unlinks items
- **WHEN** a user requests account deletion
- **THEN** all of the user's stored records are deleted and each linked Plaid item is removed via `/item/remove`
