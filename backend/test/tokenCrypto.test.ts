import { describe, expect, it } from "vitest";
import {
	encryptToken,
	decryptToken,
	isEncryptedBlob,
} from "../src/store/tokenCrypto.js";

const KEY = "0".repeat(64); // 32 zero-bytes as hex

describe("encryptToken / decryptToken", () => {
	it("round-trips an access token", () => {
		const plain = "access-sandbox-abc123";
		const blob = encryptToken(plain, KEY);
		expect(decryptToken(blob, KEY)).toBe(plain);
	});

	it("produces different ciphertexts for the same plaintext (random IV)", () => {
		const plain = "access-sandbox-xyz";
		const a = encryptToken(plain, KEY);
		const b = encryptToken(plain, KEY);
		expect(a).not.toBe(b);
		expect(decryptToken(a, KEY)).toBe(plain);
		expect(decryptToken(b, KEY)).toBe(plain);
	});

	it("throws on tampered ciphertext (auth tag mismatch)", () => {
		const blob = encryptToken("secret", KEY);
		const [iv, tag, ct] = blob.split(":");
		const tampered = `${iv}:${tag}:${ct.slice(0, -2)}00`;
		expect(() => decryptToken(tampered, KEY)).toThrow();
	});

	it("throws on malformed blob", () => {
		expect(() => decryptToken("not-a-blob", KEY)).toThrow("Malformed");
	});
});

describe("isEncryptedBlob", () => {
	it("recognises a blob produced by encryptToken", () => {
		const blob = encryptToken("tok", KEY);
		expect(isEncryptedBlob(blob)).toBe(true);
	});

	it("does not recognise a raw access token", () => {
		expect(isEncryptedBlob("access-sandbox-abc123")).toBe(false);
	});
});
