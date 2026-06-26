/**
 * RFC 6238 TOTP (time-based one-time passwords) + RFC 4648 base32, plus
 * single-use recovery codes — the second-factor primitives for two-factor-auth.
 *
 * Implemented on the Web Crypto API (`crypto.subtle`) so it runs in Convex's
 * default V8 runtime alongside lib/encryption.ts — no `"use node"` directive.
 *
 * Authenticator apps (Google Authenticator, 1Password, etc.) implement the same
 * standard: HMAC-SHA1 over a 30-second counter, truncated to 6 digits.
 */

import { safeEqual } from "./encryption.js";
import { hashToken } from "./tokens.js";

const DIGITS = 6;
const PERIOD_SECONDS = 30;
const SECRET_BYTES = 20; // 160-bit shared secret (RFC 4226 §4 recommendation)
const ISSUER = "ExpenseOS";

const BASE32_ALPHABET = "ABCDEFGHIJKLMNOPQRSTUVWXYZ234567"; // RFC 4648

// Copy into a fresh ArrayBuffer so Web Crypto's BufferSource typing is satisfied
// regardless of the source Uint8Array's backing store (mirrors encryption.ts).
function ab(bytes: Uint8Array): ArrayBuffer {
  const out = new ArrayBuffer(bytes.byteLength);
  new Uint8Array(out).set(bytes);
  return out;
}

export function base32Encode(bytes: Uint8Array): string {
  let bits = 0;
  let value = 0;
  let output = "";
  for (const b of bytes) {
    value = (value << 8) | b;
    bits += 8;
    while (bits >= 5) {
      output += BASE32_ALPHABET[(value >>> (bits - 5)) & 31];
      bits -= 5;
    }
  }
  if (bits > 0) {
    output += BASE32_ALPHABET[(value << (5 - bits)) & 31];
  }
  return output;
}

export function base32Decode(input: string): Uint8Array {
  const clean = input.replace(/=+$/, "").replace(/\s+/g, "").toUpperCase();
  let bits = 0;
  let value = 0;
  const out: number[] = [];
  for (const ch of clean) {
    const idx = BASE32_ALPHABET.indexOf(ch);
    if (idx === -1) throw new Error(`Invalid base32 character: ${ch}`);
    value = (value << 5) | idx;
    bits += 5;
    if (bits >= 8) {
      out.push((value >>> (bits - 8)) & 0xff);
      bits -= 8;
    }
  }
  return new Uint8Array(out);
}

/** Fresh base32-encoded TOTP shared secret for a new enrollment. */
export function generateTotpSecret(): string {
  return base32Encode(crypto.getRandomValues(new Uint8Array(SECRET_BYTES)));
}

/**
 * `otpauth://` provisioning URI an authenticator app reads from a QR code.
 * @param account the user's email, shown in the authenticator's account list.
 */
export function otpauthUri(secretBase32: string, account: string, issuer = ISSUER): string {
  // Canonical otpauth label is `Issuer:Account` with the colon kept literal and
  // each side percent-encoded individually.
  const label = `${encodeURIComponent(issuer)}:${encodeURIComponent(account)}`;
  const params = new URLSearchParams({
    secret: secretBase32,
    issuer,
    algorithm: "SHA1",
    digits: String(DIGITS),
    period: String(PERIOD_SECONDS)
  });
  return `otpauth://totp/${label}?${params.toString()}`;
}

// HOTP (RFC 4226): HMAC-SHA1(secret, counter) → dynamically-truncated N-digit code.
async function hotp(secret: Uint8Array, counter: number): Promise<string> {
  const key = await crypto.subtle.importKey("raw", ab(secret), { name: "HMAC", hash: "SHA-1" }, false, ["sign"]);
  const message = new Uint8Array(8);
  let c = counter;
  for (let i = 7; i >= 0; i--) {
    message[i] = c & 0xff;
    c = Math.floor(c / 256);
  }
  const sig = new Uint8Array(await crypto.subtle.sign("HMAC", key, ab(message)));
  const offset = sig[sig.length - 1] & 0x0f;
  const binary =
    ((sig[offset] & 0x7f) << 24) |
    (sig[offset + 1] << 16) |
    (sig[offset + 2] << 8) |
    sig[offset + 3];
  return (binary % 10 ** DIGITS).toString().padStart(DIGITS, "0");
}

/** The TOTP code valid at a given wall-clock time (ms since epoch). */
export async function totpCodeAt(secretBase32: string, timeMs: number): Promise<string> {
  const counter = Math.floor(timeMs / 1000 / PERIOD_SECONDS);
  return hotp(base32Decode(secretBase32), counter);
}

/**
 * Find the absolute counter step a presented code matches, tolerating ±`window`
 * time-steps for clock drift, or null if none matches. The returned step lets
 * callers reject replays (a step ≤ the last-consumed one). Constant-time compare;
 * returns null on malformed input.
 */
export async function findTotpMatch(
  secretBase32: string,
  code: string,
  timeMs: number,
  window = 1
): Promise<number | null> {
  const target = code.trim();
  if (!/^\d{6}$/.test(target)) return null;
  let secret: Uint8Array;
  try {
    secret = base32Decode(secretBase32);
  } catch {
    return null;
  }
  const counter = Math.floor(timeMs / 1000 / PERIOD_SECONDS);
  let matchedStep: number | null = null;
  // Scan every candidate in the window (no early return) so timing does not leak
  // which step matched.
  for (let w = -window; w <= window; w++) {
    const candidate = await hotp(secret, counter + w);
    if (safeEqual(candidate, target)) matchedStep = counter + w;
  }
  return matchedStep;
}

/**
 * Verify a presented code against the secret, tolerating ±`window` time-steps
 * for clock drift (window=1 → accepts the current, previous, and next 30s code).
 */
export async function verifyTotpCode(
  secretBase32: string,
  code: string,
  timeMs: number,
  window = 1
): Promise<boolean> {
  return (await findTotpMatch(secretBase32, code, timeMs, window)) !== null;
}

// ── Recovery codes ──────────────────────────────────────────────────────────

const RECOVERY_CODE_COUNT = 10;

/** Normalize a recovery code for hashing/lookup: strip dashes/space, uppercase. */
export function normalizeRecoveryCode(code: string): string {
  return code.replace(/[\s-]/g, "").toUpperCase();
}

/**
 * Generate display-once recovery codes (formatted `XXXX-XXXX`) usable in place
 * of a TOTP code. Returns the plaintext codes; callers must store only hashes.
 */
export function generateRecoveryCodes(count = RECOVERY_CODE_COUNT): string[] {
  const codes: string[] = [];
  for (let i = 0; i < count; i++) {
    // 5 random bytes → 8 base32 chars (40 bits of entropy per code).
    const raw = base32Encode(crypto.getRandomValues(new Uint8Array(5))).slice(0, 8);
    codes.push(`${raw.slice(0, 4)}-${raw.slice(4, 8)}`);
  }
  return codes;
}

/** SHA-256 hash of a normalized recovery code, for at-rest storage/comparison. */
export async function hashRecoveryCode(code: string): Promise<string> {
  return hashToken(normalizeRecoveryCode(code));
}
