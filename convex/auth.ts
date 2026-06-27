import { ConvexError, v } from "convex/values";
import {
  action,
  internalMutation,
  mutation,
  query,
  type MutationCtx,
  type QueryCtx
} from "./_generated/server.js";
import { internal } from "./_generated/api.js";
import type { Id } from "./_generated/dataModel.js";
import { emailVerificationEmail, passwordResetEmail, sendEmail } from "./lib/email.js";
import { hashPassword, verifyPassword } from "./lib/password.js";
import { clearFailures, lockoutError, recordFailure } from "./lib/rateLimit.js";
import { generateToken, hashToken } from "./lib/tokens.js";
import { isValidEmail, normalizeEmail, passwordStrengthError } from "./lib/validation.js";

const SESSION_TTL_MS = 30 * 24 * 60 * 60 * 1000; // 30 days.
const PASSWORD_RESET_TTL_MS = 60 * 60 * 1000; // 1 hour.
const EMAIL_VERIFY_TTL_MS = 24 * 60 * 60 * 1000; // 24 hours.

// A throwaway hash used to keep sign-in timing uniform when the email is unknown,
// so a wrong email and a wrong password cost roughly the same (anti-enumeration).
const DUMMY_HASH =
  "pbkdf2$600000$AAAAAAAAAAAAAAAAAAAAAA==$AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA=";

async function createSession(
  ctx: MutationCtx,
  userId: Id<"users">,
  assuranceLevel: "aal1" | "aal2"
): Promise<string> {
  const token = generateToken();
  const now = Date.now();
  await ctx.db.insert("sessions", {
    userId,
    tokenHash: await hashToken(token),
    assuranceLevel,
    expiresAt: now + SESSION_TTL_MS,
    createdAt: now
  });
  return token;
}

/** Resolve a presented bearer token to its live (unexpired) session + user. */
export async function resolveSession(ctx: QueryCtx, token: string) {
  const tokenHash = await hashToken(token);
  const session = await ctx.db
    .query("sessions")
    .withIndex("by_token", (q) => q.eq("tokenHash", tokenHash))
    .first();

  if (!session || session.expiresAt < Date.now()) return null;

  const user = await ctx.db.get(session.userId);
  if (!user) return null;

  return { session, user };
}

/**
 * Resolve a session for a financial-data route, enforcing the assurance gate:
 * when the user has 2FA enabled, the session must have completed the second
 * factor (aal2). Throws otherwise so the client can route to sign-in / 2FA.
 */
export async function requireAssuredSession(ctx: QueryCtx, token: string) {
  const resolved = await resolveSession(ctx, token);
  if (!resolved) {
    throw new ConvexError("Unauthorized");
  }
  if (resolved.user.totpEnabled && resolved.session.assuranceLevel !== "aal2") {
    throw new ConvexError("Two-factor verification required.");
  }
  return resolved;
}

export const signUp = mutation({
  args: { email: v.string(), password: v.string() },
  handler: async (ctx, { email, password }) => {
    const normalized = normalizeEmail(email);
    if (!isValidEmail(normalized)) {
      throw new ConvexError("Enter a valid email address.");
    }
    const weak = passwordStrengthError(password);
    if (weak) {
      throw new ConvexError(weak);
    }

    const existing = await ctx.db
      .query("users")
      .withIndex("by_email", (q) => q.eq("email", normalized))
      .first();
    if (existing) {
      throw new ConvexError("That email is already registered.");
    }

    const userId = await ctx.db.insert("users", {
      email: normalized,
      passwordHash: await hashPassword(password),
      emailVerified: false,
      totpEnabled: false,
      createdAt: Date.now()
    });

    const token = await createSession(ctx, userId, "aal1");
    return { token, email: normalized };
  }
});

/**
 * Sign in with email + password (first factor).
 *
 * Returns a discriminated result rather than throwing on bad credentials: a
 * Convex mutation that throws rolls back ALL its writes, which would erase the
 * rate-limit failure we just recorded. So the failure path commits and returns
 * `{ ok: false }`; the client turns that into a user-facing error.
 */
export const signIn = mutation({
  args: { email: v.string(), password: v.string() },
  handler: async (ctx, { email, password }) => {
    const normalized = normalizeEmail(email);
    const rlKey = `signin:${normalized}`;
    const locked = await lockoutError(ctx, rlKey);
    if (locked) {
      return { ok: false as const, error: locked };
    }

    const user = await ctx.db
      .query("users")
      .withIndex("by_email", (q) => q.eq("email", normalized))
      .first();

    // Always run a verification to keep timing uniform whether or not the user exists.
    const ok = await verifyPassword(password, user?.passwordHash ?? DUMMY_HASH);
    if (!user || !ok) {
      await recordFailure(ctx, rlKey);
      return { ok: false as const, error: "Incorrect email or password." };
    }
    await clearFailures(ctx, rlKey);

    // Password is the first factor (aal1). If 2FA is enabled the client must call
    // twoFactor.verifyTotp to upgrade the session to aal2 before financial data.
    const token = await createSession(ctx, user._id, "aal1");
    return { ok: true as const, token, email: user.email, requiresTwoFactor: user.totpEnabled };
  }
});

// --- Plaid Layer phone login (instant onboarding) ------------------------------

const layerIdentityArg = v.object({
  firstName: v.optional(v.string()),
  lastName: v.optional(v.string()),
  email: v.optional(v.string()),
  street: v.optional(v.string()),
  street2: v.optional(v.string()),
  city: v.optional(v.string()),
  region: v.optional(v.string()),
  postalCode: v.optional(v.string()),
  country: v.optional(v.string()),
  dateOfBirth: v.optional(v.string())
});

/**
 * Find-or-create a user by their Plaid-verified phone number and open a session.
 *
 * The phone number is trusted because Plaid Layer runs the OTP itself — a returned
 * `phone_number` is proof of ownership, so this is the authentication step. The
 * Layer email lives only inside `identity` (never the top-level `email` field) so
 * it can't collide with an email/password account. Phone users have no TOTP, so an
 * aal1 session already satisfies `requireAssuredSession`.
 *
 * Called only from the server-trusted `plaid:loginWithLayer` action (after it has
 * exchanged the public token), never directly by a client.
 */
export const upsertLayerUser = internalMutation({
  args: { phoneNumber: v.string(), identity: layerIdentityArg },
  handler: async (ctx, { phoneNumber, identity }) => {
    const existing = await ctx.db
      .query("users")
      .withIndex("by_phone", (q) => q.eq("phoneNumber", phoneNumber))
      .first();

    let userId: Id<"users">;
    if (existing) {
      userId = existing._id;
      // Refresh the permissioned identity on every login (it may have changed).
      await ctx.db.patch(userId, { identity, phoneVerified: true });
    } else {
      userId = await ctx.db.insert("users", {
        phoneNumber,
        phoneVerified: true,
        identity,
        emailVerified: false,
        totpEnabled: false,
        createdAt: Date.now()
      });
    }

    const token = await createSession(ctx, userId, "aal1");
    const displayName = identity.firstName ?? phoneNumber;
    return { token, userId, displayName, phoneNumber };
  }
});

export const signOut = mutation({
  args: { token: v.string() },
  handler: async (ctx, { token }) => {
    const tokenHash = await hashToken(token);
    const session = await ctx.db
      .query("sessions")
      .withIndex("by_token", (q) => q.eq("tokenHash", tokenHash))
      .first();
    if (session) {
      await ctx.db.delete(session._id);
    }
    return { ok: true };
  }
});

/** Current account for a bearer token, or null if the session is invalid/expired. */
export const me = query({
  args: { token: v.string() },
  handler: async (ctx, { token }) => {
    const resolved = await resolveSession(ctx, token);
    if (!resolved) return null;
    const { user } = resolved;
    return {
      email: user.email ?? null,
      phoneNumber: user.phoneNumber ?? null,
      // What to show as the account label: email, else phone, else a fallback.
      displayName: user.email ?? user.phoneNumber ?? "Account",
      emailVerified: user.emailVerified,
      totpEnabled: user.totpEnabled,
      assuranceLevel: resolved.session.assuranceLevel
    };
  }
});

// --- Single-use email tokens (task 2.5) ----------------------------------------

type AuthTokenPurpose = "emailVerify" | "passwordReset";

/** Mint a fresh single-use token, persisting only its hash, and return the raw value. */
async function mintAuthToken(
  ctx: MutationCtx,
  userId: Id<"users">,
  purpose: AuthTokenPurpose,
  ttlMs: number
): Promise<string> {
  const token = generateToken();
  await ctx.db.insert("authTokens", {
    userId,
    tokenHash: await hashToken(token),
    purpose,
    expiresAt: Date.now() + ttlMs
  });
  return token;
}

/**
 * Look up a presented raw token, validating purpose / expiry / single-use, and
 * mark it consumed. Returns the row (for its `userId`) or null when invalid.
 */
async function consumeAuthToken(ctx: MutationCtx, token: string, purpose: AuthTokenPurpose) {
  const tokenHash = await hashToken(token);
  const row = await ctx.db
    .query("authTokens")
    .withIndex("by_hash", (q) => q.eq("tokenHash", tokenHash))
    .first();
  if (!row || row.purpose !== purpose || row.usedAt || row.expiresAt < Date.now()) {
    return null;
  }
  await ctx.db.patch(row._id, { usedAt: Date.now() });
  return row;
}

// --- Password reset (task 2.5) -------------------------------------------------

/**
 * Internal: mint a reset token for `email` if the account exists. The result
 * (which reveals whether the email is registered) never reaches the client — the
 * public `requestPasswordReset` action discards it after emailing.
 */
export const preparePasswordReset = internalMutation({
  args: { email: v.string() },
  handler: async (ctx, { email }) => {
    const normalized = normalizeEmail(email);
    // Throttle reset-email sends per address (anti email-bombing). Over the cap we
    // silently mint nothing — consistent with the always-`{ok:true}` outer contract.
    const key = `pwreset:${normalized}`;
    if (await lockoutError(ctx, key)) return null;
    await recordFailure(ctx, key);

    const user = await ctx.db
      .query("users")
      .withIndex("by_email", (q) => q.eq("email", normalized))
      .first();
    if (!user) return null;
    const token = await mintAuthToken(ctx, user._id, "passwordReset", PASSWORD_RESET_TTL_MS);
    return { token, email: user.email };
  }
});

/**
 * Request a password-reset email. Always returns `{ ok: true }` regardless of
 * whether the email is registered, so the response can't be used to enumerate
 * accounts. The email send happens here (an action, which can `fetch`).
 */
export const requestPasswordReset = action({
  args: { email: v.string() },
  handler: async (ctx, { email }) => {
    const prepared = await ctx.runMutation(internal.auth.preparePasswordReset, { email });
    if (prepared) {
      await sendEmail(passwordResetEmail(prepared.email, prepared.token));
    }
    return { ok: true as const };
  }
});

/**
 * Complete a password reset with the emailed token. Validates strength before
 * consuming the token (so a weak password doesn't burn it), then rotates the
 * hash and revokes every existing session — a reset means the old credential is
 * no longer trusted.
 */
export const resetPassword = mutation({
  args: { token: v.string(), newPassword: v.string() },
  handler: async (ctx, { token, newPassword }) => {
    const weak = passwordStrengthError(newPassword);
    if (weak) {
      return { ok: false as const, error: weak };
    }

    const row = await consumeAuthToken(ctx, token, "passwordReset");
    if (!row) {
      return { ok: false as const, error: "This reset code is invalid or has expired." };
    }

    await ctx.db.patch(row.userId, { passwordHash: await hashPassword(newPassword) });

    const sessions = await ctx.db
      .query("sessions")
      .withIndex("by_user", (q) => q.eq("userId", row.userId))
      .collect();
    for (const session of sessions) {
      await ctx.db.delete(session._id);
    }

    return { ok: true as const };
  }
});

// --- Email verification (task 2.5) ---------------------------------------------

/** Internal: mint a verification token for the session's user (if not already verified). */
export const prepareEmailVerification = internalMutation({
  args: { sessionToken: v.string() },
  handler: async (
    ctx,
    { sessionToken }
  ): Promise<
    | { status: "minted"; token: string; email: string }
    | { status: "alreadyVerified" }
    | { status: "noSession" }
  > => {
    const resolved = await resolveSession(ctx, sessionToken);
    if (!resolved) return { status: "noSession" };
    // No email to verify (phone-login account) is treated as nothing-to-do.
    if (resolved.user.emailVerified || !resolved.user.email) return { status: "alreadyVerified" };
    const email = resolved.user.email;
    // Throttle verification-email re-sends per user (anti email-bombing).
    const key = `emailverify:${resolved.user._id}`;
    if (await lockoutError(ctx, key)) return { status: "noSession" };
    await recordFailure(ctx, key);
    const token = await mintAuthToken(ctx, resolved.user._id, "emailVerify", EMAIL_VERIFY_TTL_MS);
    return { status: "minted", token, email };
  }
});

/** Send (or re-send) the email-verification message for the signed-in account. */
export const requestEmailVerification = action({
  args: { token: v.string() },
  handler: async (ctx, { token }): Promise<{ ok: true; alreadyVerified: boolean }> => {
    const prepared = await ctx.runMutation(internal.auth.prepareEmailVerification, {
      sessionToken: token
    });
    if (prepared.status === "minted") {
      await sendEmail(emailVerificationEmail(prepared.email, prepared.token));
      return { ok: true, alreadyVerified: false };
    }
    // noSession or alreadyVerified — either way, nothing was emailed.
    return { ok: true, alreadyVerified: prepared.status === "alreadyVerified" };
  }
});

/** Confirm an email address with the emailed token. */
export const verifyEmail = mutation({
  args: { token: v.string() },
  handler: async (ctx, { token }) => {
    const row = await consumeAuthToken(ctx, token, "emailVerify");
    if (!row) {
      return { ok: false as const, error: "This verification code is invalid or has expired." };
    }
    await ctx.db.patch(row.userId, { emailVerified: true });
    return { ok: true as const };
  }
});
