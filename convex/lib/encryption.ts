/**
 * AES-256-GCM envelope encryption for secrets at rest (Plaid access tokens,
 * TOTP secrets) — design.md D2.
 *
 * Implemented on the Web Crypto API (`crypto.subtle`) so it runs in Convex's
 * default V8 runtime — no `"use node"` directive, no Node-version pin, and
 * callable directly from queries/mutations as well as actions.
 *
 * Scheme:
 *  - A master key (32 bytes) lives only in the Convex env var
 *    `ENCRYPTION_MASTER_KEY` (base64). Never written to a table, never sent to
 *    a client.
 *  - Each secret gets a fresh random 32-byte data-encryption key (DEK).
 *  - The plaintext is encrypted under the DEK (AES-256-GCM, random 12-byte IV).
 *  - The DEK is wrapped (encrypted) under the master key (AES-256-GCM, own IV).
 *  - Only ciphertext + wrapped DEK + IVs are persisted. (Web Crypto appends the
 *    16-byte GCM auth tag to each ciphertext, so tags are not stored separately.)
 *
 * Plaintext and the DEK exist only transiently in memory.
 */

const KEY_BYTES = 32; // AES-256
const IV_BYTES = 12; // GCM standard nonce size

export interface EncryptedBlob {
  ciphertext: string; // base64 (includes GCM auth tag)
  iv: string; // base64
  wrappedKey: string; // base64 — DEK encrypted under the master key (includes tag)
  keyIv: string; // base64
}

function toBase64(bytes: Uint8Array): string {
  let binary = "";
  for (const b of bytes) {
    binary += String.fromCharCode(b);
  }
  return btoa(binary);
}

function fromBase64(value: string): Uint8Array {
  const binary = atob(value);
  const bytes = new Uint8Array(binary.length);
  for (let i = 0; i < binary.length; i++) {
    bytes[i] = binary.charCodeAt(i);
  }
  return bytes;
}

function randomBytes(length: number): Uint8Array {
  return crypto.getRandomValues(new Uint8Array(length));
}

// Copy into a fresh ArrayBuffer-backed buffer so Web Crypto's BufferSource
// typing is satisfied regardless of the source Uint8Array's backing store.
function ab(bytes: Uint8Array): ArrayBuffer {
  const out = new ArrayBuffer(bytes.byteLength);
  new Uint8Array(out).set(bytes);
  return out;
}

function loadMasterKey(): Uint8Array {
  const raw = process.env.ENCRYPTION_MASTER_KEY;
  if (!raw) {
    throw new Error(
      "ENCRYPTION_MASTER_KEY is not set. Generate one with `openssl rand -base64 32` and set it via `npx convex env set ENCRYPTION_MASTER_KEY ...`."
    );
  }
  const key = fromBase64(raw);
  if (key.length !== KEY_BYTES) {
    throw new Error(
      `ENCRYPTION_MASTER_KEY must decode to ${KEY_BYTES} bytes (got ${key.length}). Use \`openssl rand -base64 32\`.`
    );
  }
  return key;
}

async function importAesKey(raw: Uint8Array): Promise<CryptoKey> {
  return crypto.subtle.importKey("raw", ab(raw), { name: "AES-GCM" }, false, [
    "encrypt",
    "decrypt"
  ]);
}

async function gcmEncrypt(key: CryptoKey, plaintext: Uint8Array): Promise<{ ciphertext: Uint8Array; iv: Uint8Array }> {
  const iv = randomBytes(IV_BYTES);
  const buf = await crypto.subtle.encrypt({ name: "AES-GCM", iv: ab(iv) }, key, ab(plaintext));
  return { ciphertext: new Uint8Array(buf), iv };
}

async function gcmDecrypt(key: CryptoKey, ciphertext: Uint8Array, iv: Uint8Array): Promise<Uint8Array> {
  const buf = await crypto.subtle.decrypt({ name: "AES-GCM", iv: ab(iv) }, key, ab(ciphertext));
  return new Uint8Array(buf);
}

/**
 * Encrypt a plaintext secret into a persistable {@link EncryptedBlob}.
 * Accepts an optional master key (raw bytes) for testing; defaults to the env var.
 */
export async function encryptSecret(
  plaintext: string,
  masterKeyBytes: Uint8Array = loadMasterKey()
): Promise<EncryptedBlob> {
  const dekBytes = randomBytes(KEY_BYTES);
  const dek = await importAesKey(dekBytes);
  const masterKey = await importAesKey(masterKeyBytes);

  const data = await gcmEncrypt(dek, new TextEncoder().encode(plaintext));
  const wrapped = await gcmEncrypt(masterKey, dekBytes);
  dekBytes.fill(0);

  return {
    ciphertext: toBase64(data.ciphertext),
    iv: toBase64(data.iv),
    wrappedKey: toBase64(wrapped.ciphertext),
    keyIv: toBase64(wrapped.iv)
  };
}

/**
 * Decrypt an {@link EncryptedBlob} back to plaintext. GCM auth tags guarantee
 * tampering (or a wrong master key) rejects rather than returning bad data.
 */
export async function decryptSecret(
  blob: EncryptedBlob,
  masterKeyBytes: Uint8Array = loadMasterKey()
): Promise<string> {
  const masterKey = await importAesKey(masterKeyBytes);
  const dekBytes = await gcmDecrypt(masterKey, fromBase64(blob.wrappedKey), fromBase64(blob.keyIv));
  const dek = await importAesKey(dekBytes);
  dekBytes.fill(0);

  const plaintext = await gcmDecrypt(dek, fromBase64(blob.ciphertext), fromBase64(blob.iv));
  return new TextDecoder().decode(plaintext);
}

/** Constant-time comparison of two strings (e.g. token hashes). */
export function safeEqual(a: string, b: string): boolean {
  const ab = new TextEncoder().encode(a);
  const bb = new TextEncoder().encode(b);
  if (ab.length !== bb.length) {
    return false;
  }
  let diff = 0;
  for (let i = 0; i < ab.length; i++) {
    diff |= ab[i] ^ bb[i];
  }
  return diff === 0;
}

/** Generate a fresh 32-byte master key as base64 (for setup/tests). */
export function generateMasterKey(): string {
  return toBase64(randomBytes(KEY_BYTES));
}
