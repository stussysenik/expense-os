import { createCipheriv, createDecipheriv, randomBytes } from "node:crypto";

const ALGO = "aes-256-gcm" as const;
const IV_BYTES = 12;
const TAG_BYTES = 16;

/**
 * AES-256-GCM encrypt. Returns `iv:authTag:ciphertext` (all hex-encoded).
 * Commitment from Plaid security questionnaire: access tokens never stored plaintext.
 */
export function encryptToken(plaintext: string, keyHex: string): string {
	const key = Buffer.from(keyHex, "hex");
	const iv = randomBytes(IV_BYTES);
	const cipher = createCipheriv(ALGO, key, iv);
	const encrypted = Buffer.concat([
		cipher.update(plaintext, "utf8"),
		cipher.final(),
	]);
	const tag = cipher.getAuthTag();
	return `${iv.toString("hex")}:${tag.toString("hex")}:${encrypted.toString("hex")}`;
}

/**
 * AES-256-GCM decrypt. Accepts the `iv:authTag:ciphertext` format from encryptToken.
 * Returns the original plaintext access token.
 */
export function decryptToken(blob: string, keyHex: string): string {
	const [ivHex, tagHex, ciphertextHex] = blob.split(":");
	if (!ivHex || !tagHex || !ciphertextHex) {
		throw new Error("Malformed encrypted token blob");
	}
	const key = Buffer.from(keyHex, "hex");
	const iv = Buffer.from(ivHex, "hex");
	const tag = Buffer.from(tagHex, "hex");
	if (iv.length !== IV_BYTES || tag.length !== TAG_BYTES) {
		throw new Error("Invalid IV or auth tag length");
	}
	const decipher = createDecipheriv(ALGO, key, iv);
	decipher.setAuthTag(tag);
	return Buffer.concat([
		decipher.update(Buffer.from(ciphertextHex, "hex")),
		decipher.final(),
	]).toString("utf8");
}

/** Returns true when the value looks like a `iv:tag:ciphertext` blob. */
export function isEncryptedBlob(value: string): boolean {
	const parts = value.split(":");
	return parts.length === 3 && parts[0].length === IV_BYTES * 2;
}
