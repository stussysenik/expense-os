## ADDED Requirements

### Requirement: Email and password sign-up
The system SHALL allow a new user to create an account with an email address and a password. Passwords SHALL be stored only as a memory-hard hash (Argon2id or scrypt), never in plaintext or reversible form.

#### Scenario: Successful sign-up
- **WHEN** a user submits a unique email and a password meeting the strength policy
- **THEN** an account is created, the password is stored as a memory-hard hash, and the user is prompted to verify their email

#### Scenario: Duplicate email rejected
- **WHEN** a user submits an email that already has an account
- **THEN** sign-up is rejected without revealing whether the email is registered beyond a generic error

#### Scenario: Weak password rejected
- **WHEN** a user submits a password that fails the strength policy
- **THEN** sign-up is rejected with a message describing the policy

### Requirement: Sign-in with session issuance
The system SHALL authenticate a user by email and password and, on success, issue an opaque session token stored hashed server-side. The iOS client SHALL persist the session token in the Keychain.

#### Scenario: Successful first-factor sign-in
- **WHEN** a user submits correct credentials for an account without 2FA enabled
- **THEN** a session token is issued and the client gains access to the user's data

#### Scenario: Invalid credentials rejected
- **WHEN** a user submits an incorrect email or password
- **THEN** sign-in fails with a generic error that does not reveal which field was wrong

#### Scenario: Sign-in attempts are rate-limited
- **WHEN** repeated failed sign-in attempts exceed the configured threshold for an account or IP
- **THEN** further attempts are throttled or temporarily locked out

### Requirement: Sign-out and session revocation
The system SHALL allow an authenticated user to sign out, invalidating the current session token server-side so it can no longer be used.

#### Scenario: Sign-out invalidates session
- **WHEN** a user signs out
- **THEN** the session token is revoked server-side and subsequent requests with it are rejected

### Requirement: Password reset
The system SHALL allow a user to reset a forgotten password via a single-use, time-limited token delivered to their verified email.

#### Scenario: Reset with valid token
- **WHEN** a user requests a reset and submits a new password with a valid, unexpired token
- **THEN** the password hash is updated, the token is consumed, and existing sessions are revoked

#### Scenario: Expired or reused token rejected
- **WHEN** a user submits a reset token that is expired or already used
- **THEN** the reset is rejected and the password is unchanged
