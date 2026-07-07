## ADDED Requirements

### Requirement: Native email/password authentication
The iOS client SHALL authenticate through the Appwrite Account API using email and
password, with no third-party identity provider. On success the session secret SHALL
be persisted in the Keychain and restored on launch.

#### Scenario: Sign in creates and stores a session
- **WHEN** a user submits valid email and password
- **THEN** an Appwrite email/password session is created and its secret is saved to the Keychain

#### Scenario: Session restored on relaunch
- **WHEN** the app launches with a stored session secret
- **THEN** `account.get()` succeeds and the user lands signed-in without re-entering credentials

#### Scenario: Invalid session is cleared
- **WHEN** a stored session secret is rejected by `account.get()`
- **THEN** the stored secret is cleared and the user is returned to the signed-out state

### Requirement: TOTP multi-factor authentication
When a user has MFA enabled, sign-in SHALL require completing a TOTP challenge before
reaching the signed-in state.

#### Scenario: MFA gate after password
- **WHEN** a user with MFA enabled signs in with a correct password
- **THEN** the client enters an awaiting-two-factor state and does not expose data until a valid TOTP challenge is completed

#### Scenario: Valid code completes sign-in
- **WHEN** the user submits a correct TOTP code for the active challenge
- **THEN** the challenge is verified and the client transitions to signed-in

### Requirement: Password recovery
The client SHALL support initiating and confirming password recovery through the
Appwrite Account recovery flow via a deep link.

#### Scenario: Recovery email requested
- **WHEN** a user requests a password reset for their email
- **THEN** an Appwrite recovery is created targeting the app's `expenseos://reset-password` deep link

#### Scenario: Recovery confirmed
- **WHEN** the user opens the recovery link and submits a new password with the recovery secret
- **THEN** `account.updateRecovery` succeeds and the password is changed
