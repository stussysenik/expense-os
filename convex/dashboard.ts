import { v } from "convex/values";
import { query } from "./_generated/server.js";
import { requireAssuredSession } from "./auth.js";
import { debtPressureScore } from "./lib/score.js";
import { monthStartUTC, spendForAccount, type SpendTxn } from "./lib/spend.js";

/**
 * Read-only unified snapshot the iOS Convex Swift client subscribes to: debt
 * (total owed + per-card detail) plus per-card spend windows and the derived
 * Debt Pressure score (Phase 5). Cards are ordered by largest current balance,
 * matching the app's "one big number" ethos. All numerics are plain JS numbers
 * (float64) so the Swift client decodes them as `Double`.
 *
 * Scoped to the authenticated user and gated on aal2 when 2FA is enabled.
 */
export const snapshot = query({
  args: { token: v.string() },
  handler: async (ctx, { token }) => {
    const resolved = await requireAssuredSession(ctx, token);

    const accounts = await ctx.db
      .query("accounts")
      .withIndex("by_user", (q) => q.eq("userId", resolved.user._id))
      .collect();

    const transactions = await ctx.db
      .query("transactions")
      .withIndex("by_user", (q) => q.eq("userId", resolved.user._id))
      .collect();

    // Group transactions by card so spend is computed per account.
    const txnsByAccount = new Map<string, SpendTxn[]>();
    for (const txn of transactions) {
      const list = txnsByAccount.get(txn.accountId) ?? [];
      list.push({ amount: txn.amount, date: txn.date, excludedFromSpend: txn.excludedFromSpend });
      txnsByAccount.set(txn.accountId, list);
    }

    const now = Date.now();
    const monthStart = monthStartUTC(now);

    const cards = accounts
      .map((account) => {
        const spend = spendForAccount(
          txnsByAccount.get(account.accountId) ?? [],
          monthStart,
          account.lastStatementDate
        );
        return {
          id: account.accountId,
          name: account.name,
          kind: account.kind,
          currentBalance: account.currentBalance ?? 0,
          statementBalance: account.statementBalance ?? null,
          minimumDue: account.minimumDue ?? null,
          dueDate: account.dueDate ?? null,
          creditLimit: account.creditLimit ?? null,
          overdue: account.overdue ?? false,
          spendMonthToDate: spend.monthToDate,
          spendStatementToDate: spend.statementToDate
        };
      })
      // Logical importance: surface the biggest debt first.
      .sort((a, b) => b.currentBalance - a.currentBalance);

    const day = 86_400_000;

    let totalOwed = 0;
    let dueWithin7 = 0;
    let dueWithin30 = 0;
    let spendMonthToDate = 0;
    let spendStatementToDate = 0;
    let nextDueDate: string | null = null;

    for (const card of cards) {
      totalOwed += card.currentBalance;
      spendMonthToDate += card.spendMonthToDate;
      spendStatementToDate += card.spendStatementToDate;

      if (card.dueDate) {
        if (nextDueDate === null || card.dueDate < nextDueDate) {
          nextDueDate = card.dueDate;
        }

        const diff = new Date(`${card.dueDate}T00:00:00Z`).getTime() - now;
        const minimum = card.minimumDue ?? 0;
        // Count anything not yet a full day overdue through the window edge.
        if (diff >= -day && diff <= 7 * day) dueWithin7 += minimum;
        if (diff >= -day && diff <= 30 * day) dueWithin30 += minimum;
      }
    }

    const round = (value: number) => Math.round(value * 100) / 100;

    const score = debtPressureScore(
      accounts.map((a) => ({
        currentBalance: a.currentBalance ?? 0,
        creditLimit: a.creditLimit ?? null,
        overdue: a.overdue ?? false
      })),
      dueWithin30,
      totalOwed
    );

    return {
      currencyCode: "USD",
      totalOwed: round(totalOwed),
      dueWithin7: round(dueWithin7),
      dueWithin30: round(dueWithin30),
      nextDueDate,
      accountCount: cards.length,
      spend: {
        monthToDate: round(spendMonthToDate),
        statementToDate: round(spendStatementToDate)
      },
      score,
      cards
    };
  }
});
