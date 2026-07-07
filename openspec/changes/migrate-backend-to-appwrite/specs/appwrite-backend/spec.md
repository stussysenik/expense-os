## ADDED Requirements

### Requirement: Appwrite as the sole backend
The system SHALL use Appwrite Cloud as the only backend for application data,
authentication, and Plaid orchestration. No Convex, Fastify, or other server SHALL
remain in the codebase.

#### Scenario: No Convex artifacts remain
- **WHEN** the repository is inspected after the migration
- **THEN** there is no `convex/` directory, no `convex` dependency, and no `convex:dev` script

#### Scenario: Client reads data through Appwrite
- **WHEN** a signed-in client loads its dashboard
- **THEN** the data is served by an Appwrite Function execution, not any other backend

### Requirement: Per-user data isolation
Every persisted document SHALL carry an owning `userId`, and every Function SHALL scope
its reads and writes to the `userId` injected by Appwrite as `x-appwrite-user-id`.

#### Scenario: Function rejects missing identity
- **WHEN** a Function executes without an `x-appwrite-user-id` header
- **THEN** it returns a 401 and reads no data

#### Scenario: Query is scoped to the caller
- **WHEN** `compute-dashboard` lists accounts
- **THEN** it queries with `Query.equal('userId', <caller>)` and returns only that user's records

### Requirement: Server-only secrets in Functions
Plaid client id/secret and the Appwrite API key SHALL exist only as Function
environment variables and SHALL never be shipped in the iOS binary or returned to the
client.

#### Scenario: Secrets absent from client responses
- **WHEN** any Function returns a response
- **THEN** the body contains no Plaid secret, Appwrite API key, or Plaid access token

### Requirement: Declarative deploy configuration
The repository SHALL declare the Appwrite project, Database collections
(`plaid_items`, `accounts`), and Functions in an `appwrite.json` so the backend can be
provisioned with the Appwrite CLI (`appwrite push`).

#### Scenario: Config drives provisioning
- **WHEN** an owner runs the documented `appwrite` CLI deploy flow
- **THEN** the collections and three Functions are created from `appwrite.json` without manual console clicks
