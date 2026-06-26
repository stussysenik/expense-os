import { describe, it, expect } from "vitest";
import {
  decryptSecret,
  encryptSecret,
  generateMasterKey,
  safeEqual,
  type EncryptedBlob
} from "./encryption.js";

const masterKey = () => {
  const b64 = generateMasterKey();
  const binary = atob(b64);
  const bytes = new Uint8Array(binary.length);
  for (let i = 0; i < binary.length; i++) bytes[i] = binary.charCodeAt(i);
  return bytes;
};

const randomB64 = (n: number) => {
  const bytes = crypto.getRandomValues(new Uint8Array(n));
  let s = "";
  for (const b of bytes) s += String.fromCharCode(b);
  return btoa(s);
};

describe("envelope encryption (AES-256-GCM, Web Crypto)", () => {
  it("round-trips a secret", async () => {
    const key = masterKey();
    const plaintext = "access-sandbox-1a2b3c4d-token";
    const blob = await encryptSecret(plaintext, key);
    expect(await decryptSecret(blob, key)).toBe(plaintext);
  });

  it("never stores plaintext in the serialized blob", async () => {
    const key = masterKey();
    const plaintext = "super-secret-plaid-token";
    const blob = await encryptSecret(plaintext, key);
    const serialized = JSON.stringify(blob);
    expect(serialized).not.toContain(plaintext);
    expect(serialized).not.toContain(btoa(plaintext));
  });

  it("produces a fresh DEK and IV per call (no deterministic ciphertext)", async () => {
    const key = masterKey();
    const a = await encryptSecret("same-input", key);
    const b = await encryptSecret("same-input", key);
    expect(a.ciphertext).not.toBe(b.ciphertext);
    expect(a.iv).not.toBe(b.iv);
    expect(a.wrappedKey).not.toBe(b.wrappedKey);
  });

  it("fails to decrypt with the wrong master key", async () => {
    const blob = await encryptSecret("token", masterKey());
    await expect(decryptSecret(blob, masterKey())).rejects.toThrow();
  });

  it("rejects tampered ciphertext (GCM auth tag)", async () => {
    const key = masterKey();
    const blob = await encryptSecret("token", key);
    const tampered: EncryptedBlob = { ...blob, ciphertext: randomB64(32) };
    await expect(decryptSecret(tampered, key)).rejects.toThrow();
  });

  it("rejects a tampered wrapped key", async () => {
    const key = masterKey();
    const blob = await encryptSecret("token", key);
    const tampered: EncryptedBlob = { ...blob, wrappedKey: randomB64(48) };
    await expect(decryptSecret(tampered, key)).rejects.toThrow();
  });

  it("loads the master key from ENCRYPTION_MASTER_KEY when none is passed", async () => {
    const prev = process.env.ENCRYPTION_MASTER_KEY;
    process.env.ENCRYPTION_MASTER_KEY = generateMasterKey();
    try {
      const blob = await encryptSecret("env-keyed-secret");
      expect(await decryptSecret(blob)).toBe("env-keyed-secret");
    } finally {
      if (prev === undefined) delete process.env.ENCRYPTION_MASTER_KEY;
      else process.env.ENCRYPTION_MASTER_KEY = prev;
    }
  });

  it("throws a helpful error when the master key is the wrong size", async () => {
    const prev = process.env.ENCRYPTION_MASTER_KEY;
    process.env.ENCRYPTION_MASTER_KEY = btoa("too-short");
    try {
      await expect(encryptSecret("x")).rejects.toThrow(/32 bytes/);
    } finally {
      if (prev === undefined) delete process.env.ENCRYPTION_MASTER_KEY;
      else process.env.ENCRYPTION_MASTER_KEY = prev;
    }
  });
});

describe("safeEqual", () => {
  it("is true for equal strings", () => {
    expect(safeEqual("abc123", "abc123")).toBe(true);
  });

  it("is false for differing strings", () => {
    expect(safeEqual("abc123", "abc124")).toBe(false);
  });

  it("is false for different lengths", () => {
    expect(safeEqual("abc", "abcd")).toBe(false);
  });
});
