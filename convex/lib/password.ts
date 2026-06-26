/**
 * Password hashing for first-factor auth (design.md D3) — PBKDF2-HMAC-SHA256 via
 * the Web Crypto API so it runs in Convex's default V8 runtime (no `"use node"`,
 * which the local Node v26 backend refuses to deploy; see D2a).
 *
 * Argon2id is the long-term preference but is native-Node only; PBKDF2 at a high
 * iteration count is OWASP-acceptable and keeps the whole auth path in V8. The
 * iteration count is encoded in the stored string so it can be raised later
 * without breaking existing hashes.
 *
 * Stored format: `pbkdf2$<iterations>$<saltB64>$<hashB64>`.
 */

import { safeEqual } from "./encryption.js";

const ITERATIONS = 600_000; // OWASP 2023 floor for PBKDF2-HMAC-SHA256.
const SALT_BYTES = 16;
const HASH_BYTES = 32; // 256-bit derived key.

function toBase64(bytes: Uint8Array): string {
  let binary = "";
  for (const b of bytes) binary += String.fromCharCode(b);
  return btoa(binary);
}

function fromBase64(value: string): Uint8Array {
  const binary = atob(value);
  const bytes = new Uint8Array(binary.length);
  for (let i = 0; i < binary.length; i++) bytes[i] = binary.charCodeAt(i);
  return bytes;
}

// Copy into a fresh ArrayBuffer-backed buffer so Web Crypto's BufferSource
// typing is satisfied (mirrors the helper in encryption.ts).
function ab(bytes: Uint8Array): ArrayBuffer {
  return bytes.slice().buffer as ArrayBuffer;
}

async function deriveBits(
  password: string,
  salt: Uint8Array,
  iterations: number
): Promise<Uint8Array> {
  const keyMaterial = await crypto.subtle.importKey(
    "raw",
    ab(new TextEncoder().encode(password)),
    "PBKDF2",
    false,
    ["deriveBits"]
  );
  const bits = await crypto.subtle.deriveBits(
    { name: "PBKDF2", salt: ab(salt), iterations, hash: "SHA-256" },
    keyMaterial,
    HASH_BYTES * 8
  );
  return new Uint8Array(bits);
}

/** Hash a plaintext password into the self-describing storage string. */
export async function hashPassword(password: string): Promise<string> {
  const salt = crypto.getRandomValues(new Uint8Array(SALT_BYTES));
  const hash = await deriveBits(password, salt, ITERATIONS);
  return `pbkdf2$${ITERATIONS}$${toBase64(salt)}$${toBase64(hash)}`;
}

/**
 * Verify a plaintext password against a stored hash. Constant-time on the digest
 * comparison; returns false (rather than throwing) on a malformed stored value.
 */
export async function verifyPassword(
  password: string,
  stored: string
): Promise<boolean> {
  const parts = stored.split("$");
  if (parts.length !== 4 || parts[0] !== "pbkdf2") return false;

  const iterations = Number(parts[1]);
  if (!Number.isInteger(iterations) || iterations <= 0) return false;

  const salt = fromBase64(parts[2]);
  const expected = parts[3];
  const actual = toBase64(await deriveBits(password, salt, iterations));
  return safeEqual(actual, expected);
}
