import { describe, expect, it, vi, beforeEach } from "vitest";

// The middleware reads CLERK_JWKS_URL at module load time, so we test the
// dev-passthrough path (no env var set) which does not require a real JWKS.

describe("clerkAuth — dev passthrough (CLERK_JWKS_URL not set)", () => {
	beforeEach(() => {
		delete process.env.CLERK_JWKS_URL;
		vi.resetModules();
	});

	it("sets userId from body when no auth header present", async () => {
		const { clerkAuth } = await import("../src/middleware/clerkAuth.js");
		const request = {
			headers: {},
			body: { userId: "u-test-123" },
			query: {},
		} as any;
		const reply = { code: vi.fn().mockReturnThis(), send: vi.fn() } as any;

		await clerkAuth(request, reply);

		expect(request.userId).toBe("u-test-123");
		expect(reply.code).not.toHaveBeenCalled();
	});

	it("sets userId from query when body has none", async () => {
		const { clerkAuth } = await import("../src/middleware/clerkAuth.js");
		const request = {
			headers: {},
			body: null,
			query: { userId: "q-user" },
		} as any;
		const reply = { code: vi.fn().mockReturnThis(), send: vi.fn() } as any;

		await clerkAuth(request, reply);

		expect(request.userId).toBe("q-user");
	});

	it("falls back to demo-user when no userId anywhere", async () => {
		const { clerkAuth } = await import("../src/middleware/clerkAuth.js");
		const request = { headers: {}, body: {}, query: {} } as any;
		const reply = { code: vi.fn().mockReturnThis(), send: vi.fn() } as any;

		await clerkAuth(request, reply);

		expect(request.userId).toBe("demo-user");
	});
});

describe("clerkAuth — JWT mode (CLERK_JWKS_URL set)", () => {
	beforeEach(() => {
		process.env.CLERK_JWKS_URL = "https://test.clerk.accounts.dev/.well-known/jwks.json";
		vi.resetModules();
	});

	it("returns 401 when Authorization header is missing", async () => {
		const { clerkAuth } = await import("../src/middleware/clerkAuth.js");
		const request = { headers: {}, body: {}, query: {} } as any;
		const mockSend = vi.fn();
		const reply = { code: vi.fn().mockReturnValue({ send: mockSend }), send: mockSend } as any;

		await clerkAuth(request, reply);

		expect(reply.code).toHaveBeenCalledWith(401);
	});

	it("returns 401 when token is malformed", async () => {
		const { clerkAuth } = await import("../src/middleware/clerkAuth.js");
		const request = {
			headers: { authorization: "Bearer not.a.jwt" },
			body: {},
			query: {},
		} as any;
		const mockSend = vi.fn();
		const reply = { code: vi.fn().mockReturnValue({ send: mockSend }), send: mockSend } as any;

		// Will fail at JWKS fetch (no real URL) → 401
		await clerkAuth(request, reply);

		expect(reply.code).toHaveBeenCalledWith(401);
	});
});
