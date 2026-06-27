/**
 * Two-factor authentication (TOTP) — enrollment, sign-in verification, recovery
 * codes, and disable. The project's first 2FA implementation (two-factor-auth spec).
 *
 * Lifecycle:
 *  1. `enrollTotp`  — generate a secret, store it encrypted but inactive, return
 *                     the `otpauth://` URI for the authenticator app.
 *  2. `confirmTotp` — verify the first code, activate 2FA, mint recovery codes
 *                     (shown once), and upgrade the current session to aal2.
 *  3. `verifyTotp`  — sign-in second factor: accept a TOTP or recovery code and
 *                     upgrade the session from aal1 → aal2.
 *  4. `disableTotp` — remove the secret + recovery codes (requires an aal2 session).
 *
 * Financial-data routes are gated on aal2 when 2FA is enabled — see
 * `requireAssuredSession` in auth.ts.
 */

import { ConvexError, v } from "convex/values";
import { mutation, query } from "./_generated/server.js";
import { resolveSession } from "./auth.js";
import { decryptSecret, encryptSecret } from "./lib/encryption.js";
import { clearFailures, lockoutError, recordFailure } from "./lib/rateLimit.js";
import {
  findTotpMatch,
  generateRecoveryCodes,
  generateTotpSecret,
  hashRecoveryCode,
  normalizeRecoveryCode,
  otpauthUri
} from "./lib/totp.js";

/** Resolve a session or throw a uniform unauthorized error. */
async function requireSession(ctx: Parameters<typeof resolveSession>[0], token: string) {
  const resolved = await resolveSession(ctx, token);
  if (!resolved) throw new ConvexError("Your session has expired. Sign in again.");
  return resolved;
}

/**
 * Begin enrollment: generate a fresh secret, persist it encrypted-but-inactive,
 * and return the provisioning URI + raw secret for the authenticator app.
 */
export const enrollTotp = mutation({
  args: { token: v.string() },
  handler: async (ctx, { token }) => {
    const { user } = await requireSession(ctx, token);
    if (user.totpEnabled) {
      throw new ConvexError("Two-factor authentication is already enabled.");
    }

    const secret = generateTotpSecret();
    await ctx.db.patch(user._id, {
      totpSecret: await encryptSecret(secret),
      totpEnabled: false
    });

    // TOTP enrollment is an email/password flow; fall back to phone/app name as
    // the authenticator label for the (rare) account without an email.
    return { secret, otpauthUri: otpauthUri(secret, user.email ?? user.phoneNumber ?? "ExpenseOS") };
  }
});

/**
 * Confirm enrollment with the first code from the authenticator. Activates 2FA,
 * replaces any prior recovery codes with a fresh single-use set (returned once),
 * and upgrades the current session to aal2.
 */
export const confirmTotp = mutation({
  args: { token: v.string(), code: v.string() },
  handler: async (ctx, { token, code }) => {
    const { user, session } = await requireSession(ctx, token);
    if (user.totpEnabled) {
      throw new ConvexError("Two-factor authentication is already enabled.");
    }
    if (!user.totpSecret) {
      throw new ConvexError("Start enrollment before confirming a code.");
    }

    const secret = await decryptSecret(user.totpSecret);
    const matchedStep = await findTotpMatch(secret, code, Date.now());
    if (matchedStep === null) {
      throw new ConvexError("That code didn't match. Check your authenticator and try again.");
    }

    // Clear any stale recovery codes from a previous enrollment, then mint fresh.
    const stale = await ctx.db
      .query("recoveryCodes")
      .withIndex("by_user", (q) => q.eq("userId", user._id))
      .collect();
    await Promise.all(stale.map((row) => ctx.db.delete(row._id)));

    const recoveryCodes = generateRecoveryCodes();
    await Promise.all(
      recoveryCodes.map(async (rc) =>
        ctx.db.insert("recoveryCodes", { userId: user._id, codeHash: await hashRecoveryCode(rc) })
      )
    );

    await ctx.db.patch(user._id, { totpEnabled: true, totpLastUsedStep: matchedStep });
    await ctx.db.patch(session._id, { assuranceLevel: "aal2" });

    return { recoveryCodes };
  }
});

/**
 * Sign-in second factor: verify a TOTP code or a single-use recovery code and
 * upgrade the session aal1 → aal2. Rate-limited per user; rejects TOTP replay
 * and recovery-code reuse.
 *
 * Returns a discriminated result (not a throw) on bad/locked codes so the
 * rate-limit failure write survives the mutation transaction (see auth.ts signIn).
 */
export const verifyTotp = mutation({
  args: { token: v.string(), code: v.string() },
  handler: async (ctx, { token, code }) => {
    const { user, session } = await requireSession(ctx, token);
    if (!user.totpEnabled || !user.totpSecret) {
      throw new ConvexError("Two-factor authentication is not enabled.");
    }

    const rlKey = `totp:${user._id}`;
    const locked = await lockoutError(ctx, rlKey);
    if (locked) {
      return { ok: false as const, error: locked };
    }

    // Try TOTP first, then fall back to a recovery code.
    const secret = await decryptSecret(user.totpSecret);
    const matchedStep = await findTotpMatch(secret, code, Date.now());
    const isFreshTotp = matchedStep !== null && matchedStep > (user.totpLastUsedStep ?? -Infinity);

    if (isFreshTotp) {
      await ctx.db.patch(user._id, { totpLastUsedStep: matchedStep });
      await ctx.db.patch(session._id, { assuranceLevel: "aal2" });
      await clearFailures(ctx, rlKey);
      return { ok: true as const, assuranceLevel: "aal2" as const, usedRecoveryCode: false };
    }

    // Recovery code path: match an unused code hash.
    if (normalizeRecoveryCode(code).length > 0) {
      const codeHash = await hashRecoveryCode(code);
      const codes = await ctx.db
        .query("recoveryCodes")
        .withIndex("by_user", (q) => q.eq("userId", user._id))
        .collect();
      const match = codes.find((row) => row.usedAt === undefined && row.codeHash === codeHash);
      if (match) {
        await ctx.db.patch(match._id, { usedAt: Date.now() });
        await ctx.db.patch(session._id, { assuranceLevel: "aal2" });
        await clearFailures(ctx, rlKey);
        return { ok: true as const, assuranceLevel: "aal2" as const, usedRecoveryCode: true };
      }
    }

    await recordFailure(ctx, rlKey);
    return { ok: false as const, error: "Invalid verification code." };
  }
});

/** Disable 2FA: requires a fully-assured (aal2) session. Wipes secret + codes. */
export const disableTotp = mutation({
  args: { token: v.string() },
  handler: async (ctx, { token }) => {
    const { user, session } = await requireSession(ctx, token);
    if (session.assuranceLevel !== "aal2") {
      throw new ConvexError("Verify two-factor authentication before disabling it.");
    }
    if (!user.totpEnabled) {
      throw new ConvexError("Two-factor authentication is not enabled.");
    }

    const codes = await ctx.db
      .query("recoveryCodes")
      .withIndex("by_user", (q) => q.eq("userId", user._id))
      .collect();
    await Promise.all(codes.map((row) => ctx.db.delete(row._id)));

    await ctx.db.patch(user._id, {
      totpSecret: undefined,
      totpEnabled: false,
      totpLastUsedStep: undefined
    });
    return { ok: true };
  }
});

/** 2FA status for the Settings screen: enabled, mid-enrollment, codes remaining. */
export const twoFactorStatus = query({
  args: { token: v.string() },
  handler: async (ctx, { token }) => {
    const resolved = await resolveSession(ctx, token);
    if (!resolved) return null;
    const { user, session } = resolved;

    let recoveryCodesRemaining = 0;
    if (user.totpEnabled) {
      const codes = await ctx.db
        .query("recoveryCodes")
        .withIndex("by_user", (q) => q.eq("userId", user._id))
        .collect();
      recoveryCodesRemaining = codes.filter((row) => row.usedAt === undefined).length;
    }

    return {
      enabled: user.totpEnabled,
      enrolling: !user.totpEnabled && user.totpSecret !== undefined,
      assuranceLevel: session.assuranceLevel,
      recoveryCodesRemaining
    };
  }
});
