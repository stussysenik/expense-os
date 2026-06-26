import { query } from "./_generated/server.js";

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
