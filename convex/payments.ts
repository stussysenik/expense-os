import { v } from "convex/values";
import { query } from "./_generated/server.js";
import { requireAssuredSession } from "./auth.js";
import { buildPaymentPlan } from "./lib/paymentPlan.js";

/**
 * Forward-ordered payment plan the iOS client subscribes to (Phase 6). Reactive and
 * user-scoped (aal2-gated when 2FA is on); a pure projection of the synced accounts —
 * no scheduling or payment execution. `next` is the focal "never miss a payment" item.
 */
export const plan = query({
  args: { token: v.string() },
  handler: async (ctx, { token }) => {
    const resolved = await requireAssuredSession(ctx, token);

    const accounts = await ctx.db
      .query("accounts")
      .withIndex("by_user", (q) => q.eq("userId", resolved.user._id))
      .collect();

    const plan = buildPaymentPlan(
      accounts.map((a) => ({
        cardId: a.accountId,
        cardName: a.name,
        statementBalance: a.statementBalance ?? null,
        minimumDue: a.minimumDue ?? null,
        dueDate: a.dueDate ?? null,
        overdue: a.overdue ?? false
      })),
      Date.now()
    );

    return { currencyCode: "USD", ...plan };
  }
});
