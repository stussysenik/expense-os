## ADDED Requirements

### Requirement: Delegate Auth to Convex
The application MUST use Convex Auth integrated with an identity provider (e.g., Clerk or Apple) for all user authentication flows.

#### Scenario: User Sign In
- **WHEN** the user attempts to sign in
- **THEN** the application MUST initiate an auth flow via the identity provider.
- **THEN** the resulting JWT MUST be passed to Convex to establish a secure, managed session.

### Requirement: Removal of Legacy Crypto
The application MUST NOT hash passwords, maintain a bespoke TOTP implementation, or generate session tokens locally on a custom Fastify server.

#### Scenario: Handling Credentials
- **WHEN** processing user credentials
- **THEN** the system MUST rely exclusively on the identity provider via Convex Auth, avoiding local custom crypto logic.
