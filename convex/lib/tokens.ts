/**
 * Opaque session tokens (design.md D3). The raw token is returned to the client
 * once and kept only there (iOS Keychain). Convex stores only its SHA-256 hash,
 * so a database read never yields a usable credential. Lookups hash the presented
 * token and match by `sessions.by_token`.
 */

const TOKEN_BYTES = 32; // 256 bits of entropy.

function toBase64Url(bytes: Uint8Array): string {
  let binary = "";
  for (const b of bytes) binary += String.fromCharCode(b);
  return btoa(binary).replace(/\+/g, "-").replace(/\//g, "_").replace(/=+$/, "");
}

function toHex(bytes: Uint8Array): string {
  return Array.from(bytes)
    .map((b) => b.toString(16).padStart(2, "0"))
    .join("");
}

/** Generate a fresh URL-safe opaque token. */
export function generateToken(): string {
  return toBase64Url(crypto.getRandomValues(new Uint8Array(TOKEN_BYTES)));
}

/** SHA-256 hash (hex) of a token — what gets persisted and indexed. */
export async function hashToken(token: string): Promise<string> {
  const bytes = new TextEncoder().encode(token);
  const digest = await crypto.subtle.digest(
    "SHA-256",
    bytes.slice().buffer as ArrayBuffer
  );
  return toHex(new Uint8Array(digest));
}
