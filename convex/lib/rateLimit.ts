/**
 * Per-key failure lockout for authentication attempts (sign-in: task 2.6,
 * TOTP verify: task 3.5). A "key" is a coarse identity bucket such as
 * `signin:<email>` or `totp:<userId>` — enough failures inside a rolling window
 * locks that bucket for a cool-off period.
 *
 * Note: per-IP limiting (also called for in the spec) needs the request IP,
 * which only Convex HTTP actions expose — not value mutations. It is added with
 * the HTTP-action surface in Phase 4. This module covers per-account lockout.
 */

import type { MutationCtx } from "../_generated/server.js";

const WINDOW_MS = 15 * 60 * 1000; // failures coalesce within a 15-minute window
const MAX_FAILURES = 5; // attempts allowed before lockout
const LOCKOUT_MS = 15 * 60 * 1000; // cool-off once locked

async function rowFor(ctx: MutationCtx, key: string) {
  return ctx.db
    .query("authAttempts")
    .withIndex("by_key", (q) => q.eq("key", key))
    .first();
}

/**
 * If `key` is currently locked out, return a user-facing message; otherwise null.
 * Callers return this in a result (they must not throw — see auth.ts signIn).
 */
export async function lockoutError(ctx: MutationCtx, key: string): Promise<string | null> {
  const row = await rowFor(ctx, key);
  const now = Date.now();
  if (row?.lockedUntil && row.lockedUntil > now) {
    const minutes = Math.ceil((row.lockedUntil - now) / 60000);
    return `Too many attempts. Try again in ${minutes} minute(s).`;
  }
  return null;
}

/** Record a failed attempt, starting a lockout once the window threshold is hit. */
export async function recordFailure(ctx: MutationCtx, key: string): Promise<void> {
  const now = Date.now();
  const row = await rowFor(ctx, key);

  if (!row || now - row.windowStart > WINDOW_MS) {
    if (row) {
      await ctx.db.patch(row._id, { failures: 1, windowStart: now, lockedUntil: undefined });
    } else {
      await ctx.db.insert("authAttempts", { key, failures: 1, windowStart: now });
    }
    return;
  }

  const failures = row.failures + 1;
  const lockedUntil = failures >= MAX_FAILURES ? now + LOCKOUT_MS : undefined;
  await ctx.db.patch(row._id, { failures, lockedUntil });
}

/** Clear the failure record after a successful attempt. */
export async function clearFailures(ctx: MutationCtx, key: string): Promise<void> {
  const row = await rowFor(ctx, key);
  if (row) await ctx.db.delete(row._id);
}
