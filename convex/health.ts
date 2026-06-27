import { query } from "./_generated/server.js";
import { hasPlaidCredentials, plaidEnvironment } from "./lib/plaidClient.js";

/**
 * Phase 0 spike query: lets the iOS Convex Swift client prove it can open a
 * reactive subscription and receive data. Replaced/expanded by real
 * authenticated queries in later phases.
 */
export const ping = query({
  args: {},
  handler: async (ctx) => {
    const userCount = (await ctx.db.query("users").collect()).length;
    return {
      ok: true,
      runtime: "v8",
      userCount
    };
  }
});

/**
 * Unauthenticated diagnostics probe for the iOS Diagnostics screen. Confirms the
 * client can reach the deployment and reports the server-side Plaid posture so the
 * app can show whether it's wired to live Plaid or the deterministic mock — without
 * having to attempt a Link flow first.
 */
export const diagnostics = query({
  args: {},
  handler: async (ctx) => {
    const userCount = (await ctx.db.query("users").collect()).length;
    return {
      ok: true,
      runtime: "v8",
      userCount,
      plaidConfigured: hasPlaidCredentials(),
      plaidEnv: plaidEnvironment(),
      serverTime: Date.now()
    };
  }
});
