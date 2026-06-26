import { describe, it, expect } from "vitest";
import { hashPassword, verifyPassword } from "./password.js";
import { generateToken, hashToken } from "./tokens.js";
import {
  isValidEmail,
  normalizeEmail,
  passwordStrengthError,
  MIN_PASSWORD_LENGTH
} from "./validation.js";

describe("password hashing (PBKDF2-HMAC-SHA256, Web Crypto)", () => {
  it("round-trips: the correct password verifies", async () => {
    const stored = await hashPassword("correct horse battery 9");
    expect(await verifyPassword("correct horse battery 9", stored)).toBe(true);
  });

  it("rejects a wrong password", async () => {
    const stored = await hashPassword("correct horse battery 9");
    expect(await verifyPassword("Tr0ubador&3", stored)).toBe(false);
  });

  it("never stores the plaintext password", async () => {
    const stored = await hashPassword("super-secret-123");
    expect(stored).not.toContain("super-secret-123");
  });

  it("uses a fresh salt per hash (same password → different stored value)", async () => {
    const a = await hashPassword("same-password-1");
    const b = await hashPassword("same-password-1");
    expect(a).not.toBe(b);
    expect(await verifyPassword("same-password-1", a)).toBe(true);
    expect(await verifyPassword("same-password-1", b)).toBe(true);
  });

  it("encodes the iteration count in the self-describing format", async () => {
    const stored = await hashPassword("with-iterations-1");
    expect(stored.startsWith("pbkdf2$600000$")).toBe(true);
    expect(stored.split("$")).toHaveLength(4);
  });

  it("returns false on a malformed stored hash instead of throwing", async () => {
    expect(await verifyPassword("anything1", "not-a-real-hash")).toBe(false);
    expect(await verifyPassword("anything1", "pbkdf2$0$$")).toBe(false);
  });
});

describe("session tokens", () => {
  it("generates high-entropy, distinct, URL-safe tokens", () => {
    const a = generateToken();
    const b = generateToken();
    expect(a).not.toBe(b);
    expect(a).toMatch(/^[A-Za-z0-9_-]+$/);
    expect(a.length).toBeGreaterThanOrEqual(40);
  });

  it("hashes deterministically (same token → same hash)", async () => {
    const token = generateToken();
    expect(await hashToken(token)).toBe(await hashToken(token));
  });

  it("hash is not the raw token and looks like SHA-256 hex", async () => {
    const token = generateToken();
    const hash = await hashToken(token);
    expect(hash).not.toBe(token);
    expect(hash).toMatch(/^[0-9a-f]{64}$/);
  });
});

describe("validation", () => {
  it("normalizes email (trim + lowercase)", () => {
    expect(normalizeEmail("  Spike@ExpenseOS.Dev ")).toBe("spike@expenseos.dev");
  });

  it("accepts well-formed and rejects malformed emails", () => {
    expect(isValidEmail("a@b.co")).toBe(true);
    expect(isValidEmail("no-at-sign")).toBe(false);
    expect(isValidEmail("two@@b.co")).toBe(false);
    expect(isValidEmail("space @b.co")).toBe(false);
  });

  it("enforces password strength", () => {
    expect(passwordStrengthError("Abcd1234")).toBeNull();
    expect(passwordStrengthError("short1")).toContain(String(MIN_PASSWORD_LENGTH));
    expect(passwordStrengthError("allletters")).toContain("number");
    expect(passwordStrengthError("12345678")).toContain("letter");
  });
});
