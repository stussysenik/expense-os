## ADDED Requirements

### Requirement: TOTP enrollment
The system SHALL allow an authenticated user to enroll a TOTP authenticator (RFC 6238). Enrollment SHALL present the secret as an `otpauth://` URI and QR code and SHALL require a valid 6-digit code before 2FA is marked active. The TOTP secret SHALL be stored encrypted at rest.

#### Scenario: Successful enrollment
- **WHEN** a user scans the QR code and submits a currently valid 6-digit code
- **THEN** 2FA is activated for the account and the secret is persisted as ciphertext

#### Scenario: Enrollment confirmation fails
- **WHEN** the user submits an incorrect or expired code during enrollment
- **THEN** 2FA is not activated and the user may retry

### Requirement: Recovery codes
At successful TOTP enrollment the system SHALL generate a set of 8–10 single-use recovery codes, display them once, and store only their hashes. Each recovery code SHALL be usable exactly once in place of a TOTP code.

#### Scenario: Recovery codes issued once
- **WHEN** 2FA enrollment completes
- **THEN** a set of single-use recovery codes is shown once and only their hashes are stored

#### Scenario: Recovery code consumed on use
- **WHEN** a user signs in using a valid, unused recovery code
- **THEN** sign-in succeeds and that recovery code is marked used and cannot be reused

### Requirement: Second-factor verification at sign-in
When 2FA is enabled, the system SHALL require a valid TOTP code (or recovery code) after a successful password step before issuing a session that can access financial data. Verification SHALL accept codes within a ±1 time-step window and SHALL reject reused codes within the same window.

#### Scenario: Sign-in requires second factor
- **WHEN** a user with 2FA enabled passes the password step
- **THEN** the session is not granted data access until a valid TOTP or recovery code is verified

#### Scenario: Valid TOTP completes sign-in
- **WHEN** the user submits a TOTP code valid within the allowed time-step window
- **THEN** a fully-assured session is issued and the user gains data access

#### Scenario: TOTP attempts are rate-limited
- **WHEN** repeated invalid TOTP submissions exceed the configured threshold
- **THEN** further verification attempts are throttled or temporarily locked out

### Requirement: Session assurance level enforcement
Sessions SHALL carry an assurance level indicating whether the second factor was completed. Once 2FA is enabled for an account, all financial-data routes SHALL require a session whose assurance level reflects a completed second factor.

#### Scenario: Partial session blocked from data
- **WHEN** a 2FA-enabled user holds a session that passed only the password step
- **THEN** financial-data queries and mutations are rejected until the second factor is completed

### Requirement: Disable 2FA
The system SHALL allow an authenticated, fully-assured user to disable 2FA, after which the stored TOTP secret and unused recovery codes are deleted.

#### Scenario: 2FA disabled
- **WHEN** a fully-assured user disables 2FA
- **THEN** the TOTP secret and remaining recovery codes are deleted and future sign-ins require only the password
