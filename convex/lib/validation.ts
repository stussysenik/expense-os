/**
 * Input validation for account auth. Kept as pure functions so they unit-test
 * cleanly and are reused by the sign-up / sign-in mutations.
 */

// Pragmatic email shape check (one @, a dot in the domain, no spaces). Real
// deliverability is confirmed by the email-verification flow (task 2.5).
const EMAIL_RE = /^[^\s@]+@[^\s@]+\.[^\s@]+$/;

export const MIN_PASSWORD_LENGTH = 8;
export const MAX_PASSWORD_LENGTH = 200;
export const MAX_EMAIL_LENGTH = 254; // RFC 5321 maximum.

export function normalizeEmail(email: string): string {
  return email.trim().toLowerCase();
}

export function isValidEmail(email: string): boolean {
  const normalized = normalizeEmail(email);
  return normalized.length <= MAX_EMAIL_LENGTH && EMAIL_RE.test(normalized);
}

/**
 * Password strength policy. Returns null when acceptable, otherwise a
 * human-readable reason. Requires length plus a mix of letters and numbers.
 */
export function passwordStrengthError(password: string): string | null {
  if (password.length < MIN_PASSWORD_LENGTH) {
    return `Password must be at least ${MIN_PASSWORD_LENGTH} characters.`;
  }
  if (password.length > MAX_PASSWORD_LENGTH) {
    return `Password must be at most ${MAX_PASSWORD_LENGTH} characters.`;
  }
  if (!/[a-zA-Z]/.test(password)) {
    return "Password must contain a letter.";
  }
  if (!/[0-9]/.test(password)) {
    return "Password must contain a number.";
  }
  return null;
}
