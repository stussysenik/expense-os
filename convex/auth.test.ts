// @vitest-environment edge-runtime
/// <reference types="vite/client" />
import { convexTest } from "convex-test";
import { afterEach, beforeEach, describe, expect, it, vi } from "vitest";
import { api, internal } from "./_generated/api.js";
import schema from "./schema.js";
import { generateMasterKey } from "./lib/encryption.js";

// Load every Convex module except test files into the in-memory backend.
const modules = import.meta.glob("./**/!(*.test).*s");

/** Assert a discriminated `{ ok }` result succeeded and narrow to the success branch. */
function expectOk<T extends { ok: boolean }>(result: T): Extract<T, { ok: true }> {
  if (!result.ok) throw new Error(`expected ok result, got ${JSON.stringify(result)}`);
  return result as Extract<T, { ok: true }>;
}

const BASE = 1_700_000_000_000;

beforeEach(() => {
  process.env.ENCRYPTION_MASTER_KEY = generateMasterKey();
  // No RESEND_API_KEY → email.ts uses the console (dev) path, so no network.
  delete process.env.RESEND_API_KEY;
  // Silence the dev email log to keep test output clean.
  vi.spyOn(console, "log").mockImplementation(() => {});
  vi.useFakeTimers();
  vi.setSystemTime(BASE);
});

afterEach(() => {
  vi.useRealTimers();
  vi.restoreAllMocks();
});

describe("password reset (task 2.5)", () => {
  it("resets the password, rotates credentials, and revokes existing sessions", async () => {
    const t = convexTest(schema, modules);
    const email = "reset@example.com";
    const { token: oldSession } = await t.mutation(api.auth.signUp, { email, password: "Password123" });

    // The pre-reset session is live.
    expect(await t.query(api.auth.me, { token: oldSession })).not.toBeNull();

    const prepared = await t.mutation(internal.auth.preparePasswordReset, { email });
    expect(prepared).not.toBeNull();

    const reset = await t.mutation(api.auth.resetPassword, {
      token: prepared!.token,
      newPassword: "BrandNew456"
    });
    expect(reset).toMatchObject({ ok: true });

    // Old session revoked.
    expect(await t.query(api.auth.me, { token: oldSession })).toBeNull();

    // Old password no longer works; new one does.
    const oldPw = await t.mutation(api.auth.signIn, { email, password: "Password123" });
    expect(oldPw.ok).toBe(false);
    const newPw = expectOk(await t.mutation(api.auth.signIn, { email, password: "BrandNew456" }));
    expect(newPw.email).toBe(email);
  });

  it("rejects a reused reset token", async () => {
    const t = convexTest(schema, modules);
    const email = "reuse@example.com";
    await t.mutation(api.auth.signUp, { email, password: "Password123" });

    const prepared = await t.mutation(internal.auth.preparePasswordReset, { email });
    const first = await t.mutation(api.auth.resetPassword, {
      token: prepared!.token,
      newPassword: "BrandNew456"
    });
    expect(first.ok).toBe(true);

    const second = await t.mutation(api.auth.resetPassword, {
      token: prepared!.token,
      newPassword: "Another789"
    });
    expect(second.ok).toBe(false);
  });

  it("rejects an expired reset token", async () => {
    const t = convexTest(schema, modules);
    const email = "expired@example.com";
    await t.mutation(api.auth.signUp, { email, password: "Password123" });

    const prepared = await t.mutation(internal.auth.preparePasswordReset, { email });
    vi.setSystemTime(BASE + 61 * 60 * 1000); // past the 1-hour TTL

    const reset = await t.mutation(api.auth.resetPassword, {
      token: prepared!.token,
      newPassword: "BrandNew456"
    });
    expect(reset.ok).toBe(false);
  });

  it("does not consume the token when the new password is too weak", async () => {
    const t = convexTest(schema, modules);
    const email = "weak@example.com";
    await t.mutation(api.auth.signUp, { email, password: "Password123" });

    const prepared = await t.mutation(internal.auth.preparePasswordReset, { email });
    const weak = await t.mutation(api.auth.resetPassword, {
      token: prepared!.token,
      newPassword: "short"
    });
    expect(weak.ok).toBe(false);

    // The same token still works with a strong password.
    const strong = await t.mutation(api.auth.resetPassword, {
      token: prepared!.token,
      newPassword: "StrongPass1"
    });
    expect(strong.ok).toBe(true);
  });

  it("requestPasswordReset returns ok for both unknown and known emails (anti-enumeration)", async () => {
    const t = convexTest(schema, modules);
    await t.mutation(api.auth.signUp, { email: "known@example.com", password: "Password123" });

    const unknown = await t.action(api.auth.requestPasswordReset, { email: "nobody@example.com" });
    expect(unknown).toMatchObject({ ok: true });

    const known = await t.action(api.auth.requestPasswordReset, { email: "known@example.com" });
    expect(known).toMatchObject({ ok: true });
  });
});

describe("email verification (task 2.5)", () => {
  it("verifies an email with a single-use token", async () => {
    const t = convexTest(schema, modules);
    const { token: session } = await t.mutation(api.auth.signUp, {
      email: "verify@example.com",
      password: "Password123"
    });

    const before = await t.query(api.auth.me, { token: session });
    expect(before?.emailVerified).toBe(false);

    const prepared = await t.mutation(internal.auth.prepareEmailVerification, {
      sessionToken: session
    });
    expect(prepared.status).toBe("minted");
    const mintedToken = (prepared as { status: "minted"; token: string }).token;

    const verify = await t.mutation(api.auth.verifyEmail, { token: mintedToken });
    expect(verify).toMatchObject({ ok: true });

    const after = await t.query(api.auth.me, { token: session });
    expect(after?.emailVerified).toBe(true);

    // Reuse is rejected.
    const reuse = await t.mutation(api.auth.verifyEmail, { token: mintedToken });
    expect(reuse.ok).toBe(false);
  });

  it("requestEmailVerification reports alreadyVerified once the email is confirmed", async () => {
    const t = convexTest(schema, modules);
    const { token: session } = await t.mutation(api.auth.signUp, {
      email: "already@example.com",
      password: "Password123"
    });

    const first = await t.action(api.auth.requestEmailVerification, { token: session });
    expect(first).toMatchObject({ ok: true, alreadyVerified: false });

    const prepared = await t.mutation(internal.auth.prepareEmailVerification, {
      sessionToken: session
    });
    await t.mutation(api.auth.verifyEmail, {
      token: (prepared as { status: "minted"; token: string }).token
    });

    const second = await t.action(api.auth.requestEmailVerification, { token: session });
    expect(second).toMatchObject({ ok: true, alreadyVerified: true });
  });
});
