import { describe, expect, it } from "vitest";
import {
  base32Decode,
  base32Encode,
  generateRecoveryCodes,
  generateTotpSecret,
  hashRecoveryCode,
  normalizeRecoveryCode,
  otpauthUri,
  totpCodeAt,
  verifyTotpCode
} from "./totp.js";

// RFC 6238 test vector secret: ASCII "12345678901234567890" (20 bytes).
const RFC_SECRET = base32Encode(new TextEncoder().encode("12345678901234567890"));

describe("base32", () => {
  it("round-trips arbitrary bytes", () => {
    const bytes = new Uint8Array([0, 1, 2, 250, 255, 128, 64, 13]);
    expect(Array.from(base32Decode(base32Encode(bytes)))).toEqual(Array.from(bytes));
  });

  it("encodes the RFC ASCII secret to the canonical base32", () => {
    expect(RFC_SECRET).toBe("GEZDGNBVGY3TQOJQGEZDGNBVGY3TQOJQ");
  });
});

describe("TOTP (RFC 6238 vectors, 6-digit SHA1)", () => {
  // 8-digit RFC values truncated to the low 6 digits.
  it("matches T=59s → 287082", async () => {
    expect(await totpCodeAt(RFC_SECRET, 59_000)).toBe("287082");
  });

  it("matches T=1111111109s → 081804", async () => {
    expect(await totpCodeAt(RFC_SECRET, 1_111_111_109_000)).toBe("081804");
  });

  it("matches T=1234567890s → 005924", async () => {
    expect(await totpCodeAt(RFC_SECRET, 1_234_567_890_000)).toBe("005924");
  });
});

describe("verifyTotpCode", () => {
  it("accepts the exact current code", async () => {
    const t = 1_111_111_109_000;
    expect(await verifyTotpCode(RFC_SECRET, await totpCodeAt(RFC_SECRET, t), t)).toBe(true);
  });

  it("accepts a code one step early/late (±30s drift)", async () => {
    const t = 1_111_111_109_000;
    const prev = await totpCodeAt(RFC_SECRET, t - 30_000);
    const next = await totpCodeAt(RFC_SECRET, t + 30_000);
    expect(await verifyTotpCode(RFC_SECRET, prev, t)).toBe(true);
    expect(await verifyTotpCode(RFC_SECRET, next, t)).toBe(true);
  });

  it("rejects a code two steps away (outside the window)", async () => {
    const t = 1_111_111_109_000;
    const far = await totpCodeAt(RFC_SECRET, t + 60_000);
    expect(await verifyTotpCode(RFC_SECRET, far, t)).toBe(false);
  });

  it("rejects malformed input without throwing", async () => {
    const t = 59_000;
    expect(await verifyTotpCode(RFC_SECRET, "abc", t)).toBe(false);
    expect(await verifyTotpCode(RFC_SECRET, "12345", t)).toBe(false);
    expect(await verifyTotpCode(RFC_SECRET, "", t)).toBe(false);
  });

  it("generates 32-char (160-bit) secrets", () => {
    expect(generateTotpSecret()).toMatch(/^[A-Z2-7]{32}$/);
  });
});

describe("otpauthUri", () => {
  it("builds a scannable provisioning URI", () => {
    const uri = otpauthUri(RFC_SECRET, "user@example.com");
    expect(uri).toContain("otpauth://totp/ExpenseOS:user%40example.com");
    expect(uri).toContain(`secret=${RFC_SECRET}`);
    expect(uri).toContain("issuer=ExpenseOS");
    expect(uri).toContain("algorithm=SHA1");
    expect(uri).toContain("digits=6");
    expect(uri).toContain("period=30");
  });
});

describe("recovery codes", () => {
  it("generates 10 unique formatted codes by default", () => {
    const codes = generateRecoveryCodes();
    expect(codes).toHaveLength(10);
    expect(new Set(codes).size).toBe(10);
    for (const code of codes) expect(code).toMatch(/^[A-Z2-7]{4}-[A-Z2-7]{4}$/);
  });

  it("normalizes dashes/spaces/case before hashing", () => {
    expect(normalizeRecoveryCode("abcd-ef gh")).toBe("ABCDEFGH");
  });

  it("hashes equal regardless of formatting, differs across codes", async () => {
    const a = await hashRecoveryCode("ABCD-EFGH");
    const b = await hashRecoveryCode("abcd efgh");
    const c = await hashRecoveryCode("ZZZZ-ZZZZ");
    expect(a).toBe(b);
    expect(a).not.toBe(c);
    expect(a).toHaveLength(64); // SHA-256 hex
  });
});
