import { mutation } from "./_generated/server.js";
import { hashPassword } from "./lib/password.js";

/**
 * Dev-only seed. Inserts one demo user (with a real PBKDF2 password hash so you
 * can sign in as it) and a handful of credit-card accounts so the per-user
 * `dashboard:snapshot` query has realistic data to project. NOT a production code
 * path — the iOS app never calls this; invoke manually via `npx convex run seed:run`.
 *
 * Demo credentials: spike@expenseos.dev / Password123
 *
 * Idempotent: clears prior users/accounts/sessions before inserting.
 */
export const run = mutation({
  args: {},
  handler: async (ctx) => {
    for (const account of await ctx.db.query("accounts").collect()) {
      await ctx.db.delete(account._id);
    }
    for (const session of await ctx.db.query("sessions").collect()) {
      await ctx.db.delete(session._id);
    }
    for (const user of await ctx.db.query("users").collect()) {
      await ctx.db.delete(user._id);
    }

    const now = Date.now();
    const userId = await ctx.db.insert("users", {
      email: "spike@expenseos.dev",
      passwordHash: await hashPassword("Password123"),
      emailVerified: true,
      totpEnabled: false,
      createdAt: now
    });

    const itemId = "item_spike_amex_chase";

    // Due dates relative to the seed date so the 7d/30d windows are meaningful.
    const cards = [
      {
        accountId: "acct_sapphire",
        name: "Chase Sapphire Reserve",
        kind: "creditCard",
        currentBalance: 4820.55,
        statementBalance: 4120.0,
        minimumDue: 145.0,
        dueDate: isoDaysFromNow(now, 4),
        creditLimit: 22000.0
      },
      {
        accountId: "acct_amex_plat",
        name: "Amex Platinum",
        kind: "chargeCard",
        currentBalance: 3110.2,
        statementBalance: 3110.2,
        minimumDue: 3110.2,
        dueDate: isoDaysFromNow(now, 12),
        creditLimit: null
      },
      {
        accountId: "acct_freedom",
        name: "Chase Freedom Unlimited",
        kind: "creditCard",
        currentBalance: 1290.75,
        statementBalance: 980.4,
        minimumDue: 40.0,
        dueDate: isoDaysFromNow(now, 25),
        creditLimit: 9000.0
      },
      {
        accountId: "acct_citi",
        name: "Citi Double Cash",
        kind: "creditCard",
        currentBalance: 642.1,
        statementBalance: 642.1,
        minimumDue: 35.0,
        dueDate: isoDaysFromNow(now, 2),
        creditLimit: 6500.0
      }
    ];

    for (const card of cards) {
      await ctx.db.insert("accounts", {
        userId,
        itemId,
        accountId: card.accountId,
        name: card.name,
        kind: card.kind,
        currentBalance: card.currentBalance,
        statementBalance: card.statementBalance,
        minimumDue: card.minimumDue,
        dueDate: card.dueDate,
        creditLimit: card.creditLimit ?? undefined,
        currencyCode: "USD",
        updatedAt: now
      });
    }

    return { ok: true, userId, accounts: cards.length };
  }
});

function isoDaysFromNow(nowMs: number, days: number): string {
  return new Date(nowMs + days * 86_400_000).toISOString().slice(0, 10);
}
