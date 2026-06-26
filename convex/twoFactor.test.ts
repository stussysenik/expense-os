// @vitest-environment edge-runtime
/// <reference types="vite/client" />
import { convexTest } from "convex-test";
import { afterEach, beforeEach, describe, expect, it, vi } from "vitest";
import { api } from "./_generated/api.js";
import schema from "./schema.js";
import { generateMasterKey } from "./lib/encryption.js";
import { totpCodeAt } from "./lib/totp.js";

// Load every Convex module except test files into the in-memory backend.
const modules = import.meta.glob("./**/!(*.test).*s");

/** Assert a discriminated `{ ok }` result succeeded and narrow to the success branch. */
function expectOk<T extends { ok: boolean }>(result: T): Extract<T, { ok: true }> {
  if (!result.ok) throw new Error(`expected ok result, got ${JSON.stringify(result)}`);
  return result as Extract<T, { ok: true }>;
}

const BASE = 1_700_000_000_000; // fixed clock so TOTP steps are deterministic

beforeEach(() => {
  process.env.ENCRYPTION_MASTER_KEY = generateMasterKey();
  vi.useFakeTimers();
  vi.setSystemTime(BASE);
});

afterEach(() => {
  vi.useRealTimers();
});

/** Sign up a user and complete TOTP enrollment; returns token, secret, codes. */
async function enroll(t: ReturnType<typeof convexTest>, email: string) {
  const { token } = await t.mutation(api.auth.signUp, { email, password: "Password123" });
  const { secret } = await t.mutation(api.twoFactor.enrollTotp, { token });
  const code = await totpCodeAt(secret, Date.now());
  const { recoveryCodes } = await t.mutation(api.twoFactor.confirmTotp, { token, code });
  return { token, secret, recoveryCodes };
}

describe("two-factor enrollment", () => {
  it("activates 2FA and returns 10 single-use recovery codes", async () => {
    const t = convexTest(schema, modules);
    const { token, recoveryCodes } = await enroll(t, "a@example.com");

    expect(recoveryCodes).toHaveLength(10);
    const status = await t.query(api.twoFactor.twoFactorStatus, { token });
    expect(status).toMatchObject({ enabled: true, recoveryCodesRemaining: 10, assuranceLevel: "aal2" });
  });

  it("rejects a wrong confirmation code", async () => {
    const t = convexTest(schema, modules);
    const { token } = await t.mutation(api.auth.signUp, { email: "b@example.com", password: "Password123" });
    await t.mutation(api.twoFactor.enrollTotp, { token });
    await expect(t.mutation(api.twoFactor.confirmTotp, { token, code: "000000" })).rejects.toThrow();
  });
});

describe("assurance gating (aal2)", () => {
  it("blocks the dashboard until the second factor is verified", async () => {
    const t = convexTest(schema, modules);
    const { secret } = await enroll(t, "c@example.com");

    // A fresh sign-in is aal1 and flags that 2FA is required.
    const signIn = expectOk(await t.mutation(api.auth.signIn, { email: "c@example.com", password: "Password123" }));
    expect(signIn.requiresTwoFactor).toBe(true);
    await expect(t.query(api.dashboard.snapshot, { token: signIn.token })).rejects.toThrow(
      /Two-factor verification required/
    );

    // Advance a step so the next code is not the enrollment replay, then verify.
    vi.setSystemTime(BASE + 60_000);
    const code = await totpCodeAt(secret, Date.now());
    const verify = await t.mutation(api.twoFactor.verifyTotp, { token: signIn.token, code });
    expect(verify).toMatchObject({ ok: true, assuranceLevel: "aal2", usedRecoveryCode: false });

    // Now the dashboard resolves (no accounts seeded → empty snapshot, no throw).
    const snap = await t.query(api.dashboard.snapshot, { token: signIn.token });
    expect(snap.accountCount).toBe(0);
  });

  it("rejects TOTP code replay within the same step", async () => {
    const t = convexTest(schema, modules);
    const { secret } = await enroll(t, "d@example.com");

    vi.setSystemTime(BASE + 60_000);
    const code = await totpCodeAt(secret, Date.now());
    const first = expectOk(await t.mutation(api.auth.signIn, { email: "d@example.com", password: "Password123" }));
    await t.mutation(api.twoFactor.verifyTotp, { token: first.token, code });

    // Same code, new sign-in session, same time step → replay must be rejected.
    const second = expectOk(await t.mutation(api.auth.signIn, { email: "d@example.com", password: "Password123" }));
    const replay = await t.mutation(api.twoFactor.verifyTotp, { token: second.token, code });
    expect(replay.ok).toBe(false);
  });
});

describe("recovery codes", () => {
  it("upgrades to aal2 once and rejects reuse", async () => {
    const t = convexTest(schema, modules);
    const { recoveryCodes } = await enroll(t, "e@example.com");
    const rc = recoveryCodes[0];

    const first = expectOk(await t.mutation(api.auth.signIn, { email: "e@example.com", password: "Password123" }));
    const verify = await t.mutation(api.twoFactor.verifyTotp, { token: first.token, code: rc });
    expect(verify).toMatchObject({ ok: true, usedRecoveryCode: true });

    const status = await t.query(api.twoFactor.twoFactorStatus, { token: first.token });
    expect(status?.recoveryCodesRemaining).toBe(9);

    const second = expectOk(await t.mutation(api.auth.signIn, { email: "e@example.com", password: "Password123" }));
    const reuse = await t.mutation(api.twoFactor.verifyTotp, { token: second.token, code: rc });
    expect(reuse.ok).toBe(false);
  });
});

describe("disable 2FA", () => {
  it("requires an aal2 session and then clears the secret + codes", async () => {
    const t = convexTest(schema, modules);
    const { token } = await enroll(t, "f@example.com"); // token is aal2 from confirm

    await t.mutation(api.twoFactor.disableTotp, { token });
    const status = await t.query(api.twoFactor.twoFactorStatus, { token });
    expect(status).toMatchObject({ enabled: false, recoveryCodesRemaining: 0 });

    // A fresh sign-in no longer requires a second factor.
    const signIn = await t.mutation(api.auth.signIn, { email: "f@example.com", password: "Password123" });
    expect(signIn).toMatchObject({ ok: true, requiresTwoFactor: false });
  });

  it("refuses to disable from an aal1 session", async () => {
    const t = convexTest(schema, modules);
    await enroll(t, "g@example.com");
    const aal1 = expectOk(await t.mutation(api.auth.signIn, { email: "g@example.com", password: "Password123" }));
    await expect(t.mutation(api.twoFactor.disableTotp, { token: aal1.token })).rejects.toThrow();
  });
});

describe("sign-in rate limiting (task 2.6)", () => {
  it("locks the account after repeated bad passwords", async () => {
    const t = convexTest(schema, modules);
    await t.mutation(api.auth.signUp, { email: "h@example.com", password: "Password123" });

    for (let i = 0; i < 5; i++) {
      const bad = await t.mutation(api.auth.signIn, { email: "h@example.com", password: "wrong" });
      expect(bad.ok).toBe(false);
    }
    // Even the correct password is now locked out.
    const locked = await t.mutation(api.auth.signIn, { email: "h@example.com", password: "Password123" });
    expect(locked).toMatchObject({ ok: false });
    expect(locked.error).toMatch(/Too many attempts/);
  });
});
