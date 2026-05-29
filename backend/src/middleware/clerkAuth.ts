import type { FastifyReply, FastifyRequest } from "fastify";

// Augment Fastify's request type so downstream handlers get typed userId.
declare module "fastify" {
	interface FastifyRequest {
		userId: string;
	}
}

interface JWKSKey {
	kty: string;
	kid: string;
	n: string;
	e: string;
}

/** Cached JWKS key set — refreshed every hour. */
let jwksCache: { keys: JWKSKey[]; fetchedAt: number } | null = null;
const JWKS_TTL_MS = 60 * 60 * 1000;

async function fetchJWKS(url: string): Promise<JWKSKey[]> {
	const now = Date.now();
	if (jwksCache && now - jwksCache.fetchedAt < JWKS_TTL_MS) {
		return jwksCache.keys;
	}
	const res = await fetch(url);
	if (!res.ok) throw new Error(`JWKS fetch failed: ${res.status}`);
	const { keys } = (await res.json()) as { keys: JWKSKey[] };
	jwksCache = { keys, fetchedAt: now };
	return keys;
}

function base64urlToBuffer(b64: string): ArrayBuffer {
	const base64 = b64.replace(/-/g, "+").replace(/_/g, "/");
	const binary = atob(base64);
	const buf = new Uint8Array(binary.length);
	for (let i = 0; i < binary.length; i++) buf[i] = binary.charCodeAt(i);
	return buf.buffer;
}

async function importRSAKey(jwk: JWKSKey): Promise<CryptoKey> {
	return crypto.subtle.importKey(
		"jwk",
		{ kty: jwk.kty, n: jwk.n, e: jwk.e, alg: "RS256", use: "sig" },
		{ name: "RSASSA-PKCS1-v1_5", hash: "SHA-256" },
		false,
		["verify"],
	);
}

async function verifyJWT(
	token: string,
	jwksUrl: string,
): Promise<{ sub: string }> {
	const [headerB64, payloadB64, sigB64] = token.split(".");
	if (!headerB64 || !payloadB64 || !sigB64) {
		throw new Error("Malformed JWT");
	}

	const header = JSON.parse(atob(headerB64.replace(/-/g, "+").replace(/_/g, "/"))) as { kid?: string; alg?: string };
	const keys = await fetchJWKS(jwksUrl);
	const jwk = header.kid
		? keys.find((k) => k.kid === header.kid)
		: keys[0];
	if (!jwk) throw new Error("No matching JWK");

	const key = await importRSAKey(jwk);
	const data = new TextEncoder().encode(`${headerB64}.${payloadB64}`);
	const sig = base64urlToBuffer(sigB64);
	const valid = await crypto.subtle.verify(
		"RSASSA-PKCS1-v1_5",
		key,
		sig,
		data,
	);
	if (!valid) throw new Error("Invalid JWT signature");

	const payload = JSON.parse(
		atob(payloadB64.replace(/-/g, "+").replace(/_/g, "/")),
	) as { sub?: string; exp?: number };

	if (payload.exp && payload.exp < Math.floor(Date.now() / 1000)) {
		throw new Error("JWT expired");
	}
	if (!payload.sub) throw new Error("JWT missing sub claim");

	return { sub: payload.sub };
}

const jwksUrl = process.env.CLERK_JWKS_URL ?? null;

/**
 * Fastify preHandler hook that validates a Clerk session JWT.
 *
 * When CLERK_JWKS_URL is not configured (dev / mock mode) the middleware is a
 * passthrough — it reads `userId` from the query string or body so existing
 * routes continue to work unchanged.
 */
export async function clerkAuth(
	request: FastifyRequest,
	reply: FastifyReply,
): Promise<void> {
	if (!jwksUrl) {
		// Dev passthrough: derive userId from body or query as before.
		const source =
			(request.body as Record<string, unknown> | null) ??
			(request.query as Record<string, unknown>);
		request.userId = (source?.userId as string | undefined) ?? "demo-user";
		return;
	}

	const auth = request.headers.authorization;
	if (!auth?.startsWith("Bearer ")) {
		return reply.code(401).send({ error: "unauthorized" });
	}

	try {
		const { sub } = await verifyJWT(auth.slice(7), jwksUrl);
		request.userId = sub;
	} catch {
		return reply.code(401).send({ error: "unauthorized" });
	}
}
