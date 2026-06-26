/**
 * Plaid webhook signature verification (build-secure-finance-hub task 7.1).
 *
 * Plaid signs each webhook with an ES256 JWT in the `Plaid-Verification` header.
 * Verification: (1) read the `kid` from the JWT header, (2) fetch the matching
 * public JWK from Plaid, (3) verify the JWT's ES256 signature, (4) confirm the JWT
 * is recent, and (5) confirm `request_body_sha256` matches the SHA-256 of the raw
 * request body — proving the body wasn't tampered with. All crypto runs on Web
 * Crypto so this stays in the V8 runtime. The Plaid key fetch lives in plaidClient.
 */

// Copy into a fresh ArrayBuffer-backed buffer so Web Crypto's BufferSource typing
// is satisfied regardless of the source Uint8Array's backing store.
function ab(bytes: Uint8Array): ArrayBuffer {
  const out = new ArrayBuffer(bytes.byteLength);
  new Uint8Array(out).set(bytes);
  return out;
}

function base64UrlToBytes(value: string): Uint8Array {
  const padded = value.replace(/-/g, "+").replace(/_/g, "/").padEnd(Math.ceil(value.length / 4) * 4, "=");
  const binary = atob(padded);
  const bytes = new Uint8Array(binary.length);
  for (let i = 0; i < binary.length; i++) bytes[i] = binary.charCodeAt(i);
  return bytes;
}

function base64UrlToJson<T>(value: string): T {
  return JSON.parse(new TextDecoder().decode(base64UrlToBytes(value))) as T;
}

/** Read the `{ alg, kid }` header of a JWT without verifying it. Returns null if malformed. */
export function parseJwtHeader(jwt: string): { alg?: string; kid?: string } | null {
  const parts = jwt.split(".");
  if (parts.length !== 3) return null;
  try {
    return base64UrlToJson(parts[0]!);
  } catch {
    return null;
  }
}

/** Lowercase hex SHA-256 of a string (matches Plaid's `request_body_sha256`). */
export async function sha256Hex(text: string): Promise<string> {
  const digest = await crypto.subtle.digest("SHA-256", ab(new TextEncoder().encode(text)));
  return Array.from(new Uint8Array(digest))
    .map((b) => b.toString(16).padStart(2, "0"))
    .join("");
}

export interface PlaidJwk {
  kty: string;
  crv: string;
  x: string;
  y: string;
}

const FIVE_MINUTES_MS = 5 * 60 * 1000;

/**
 * Verify a Plaid webhook JWT against the supplied public key and raw body.
 * Returns true only when the ES256 signature is valid, the token is fresh (iat
 * within 5 minutes of `now`), and the body hash matches.
 */
export async function verifyPlaidWebhook(
  jwt: string,
  rawBody: string,
  jwk: PlaidJwk,
  now: number
): Promise<boolean> {
  const parts = jwt.split(".");
  if (parts.length !== 3) return false;
  const [headerPart, payloadPart, signaturePart] = parts as [string, string, string];

  const header = parseJwtHeader(jwt);
  if (header?.alg !== "ES256") return false;

  // Import only the standard EC public-key members; Plaid adds non-standard fields.
  const key = await crypto.subtle.importKey(
    "jwk",
    { kty: jwk.kty, crv: jwk.crv, x: jwk.x, y: jwk.y },
    { name: "ECDSA", namedCurve: "P-256" },
    false,
    ["verify"]
  );

  const signatureValid = await crypto.subtle.verify(
    { name: "ECDSA", hash: "SHA-256" },
    key,
    ab(base64UrlToBytes(signaturePart)),
    ab(new TextEncoder().encode(`${headerPart}.${payloadPart}`))
  );
  if (!signatureValid) return false;

  let claims: { iat?: number; request_body_sha256?: string };
  try {
    claims = base64UrlToJson(payloadPart);
  } catch {
    return false;
  }

  // Reject stale tokens (replay window).
  if (typeof claims.iat !== "number" || Math.abs(now - claims.iat * 1000) > FIVE_MINUTES_MS) {
    return false;
  }

  const expected = await sha256Hex(rawBody);
  return claims.request_body_sha256 === expected;
}
