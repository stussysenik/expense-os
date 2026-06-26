// @vitest-environment edge-runtime
import { describe, expect, it } from "vitest";
import { parseJwtHeader, sha256Hex, verifyPlaidWebhook, type PlaidJwk } from "./plaidWebhook.js";

function b64url(obj: unknown): string {
  const json = JSON.stringify(obj);
  return btoa(json).replace(/\+/g, "-").replace(/\//g, "_").replace(/=+$/, "");
}

describe("parseJwtHeader", () => {
  it("reads alg + kid from a JWT header segment", () => {
    const jwt = `${b64url({ alg: "ES256", kid: "key-123" })}.${b64url({})}.sig`;
    expect(parseJwtHeader(jwt)).toEqual({ alg: "ES256", kid: "key-123" });
  });

  it("returns null for a malformed token", () => {
    expect(parseJwtHeader("not-a-jwt")).toBeNull();
  });
});

describe("sha256Hex", () => {
  it("matches the known SHA-256 of an empty string", async () => {
    expect(await sha256Hex("")).toBe(
      "e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855"
    );
  });
});

describe("verifyPlaidWebhook", () => {
  const jwk: PlaidJwk = { kty: "EC", crv: "P-256", x: "x", y: "y" };

  it("rejects a non-ES256 algorithm before touching crypto", async () => {
    const jwt = `${b64url({ alg: "HS256", kid: "k" })}.${b64url({ iat: 1 })}.sig`;
    expect(await verifyPlaidWebhook(jwt, "{}", jwk, Date.now())).toBe(false);
  });

  it("rejects a structurally invalid token", async () => {
    expect(await verifyPlaidWebhook("a.b", "{}", jwk, Date.now())).toBe(false);
  });
});
