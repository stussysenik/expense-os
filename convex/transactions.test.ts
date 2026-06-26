// @vitest-environment edge-runtime
/// <reference types="vite/client" />
import { convexTest } from "convex-test";
import { afterEach, beforeEach, describe, expect, it, vi } from "vitest";
import { api } from "./_generated/api.js";
import schema from "./schema.js";
import { generateMasterKey } from "./lib/encryption.js";

const modules = import.meta.glob("./**/!(*.test).*s");

beforeEach(() => {
  process.env.ENCRYPTION_MASTER_KEY = generateMasterKey();
  delete process.env.PLAID_CLIENT_ID;
  delete process.env.PLAID_SECRET;
  vi.useFakeTimers();
  vi.setSystemTime(1_700_000_000_000); // 2023-11-14
});

afterEach(() => {
  vi.useRealTimers();
});

async function linkAndSync(t: ReturnType<typeof convexTest>) {
  const { token } = await t.mutation(api.auth.signUp, {
    email: "spend@example.com",
    password: "Password123"
  });
  await t.action(api.plaid.exchangePublicToken, { token, publicToken: "public-sandbox" });
  return token;
}

describe("transactions sync + spend (tasks 5.1/5.3)", () => {
  it("persists the delta and classifies the payment as excluded from spend", async () => {
    const t = convexTest(schema, modules);
    const token = await linkAndSync(t);

    const { applied } = await t.action(api.plaid.syncTransactions, { token });
    expect(applied).toBe(2);

    const rows = await t.run((ctx) => ctx.db.query("transactions").collect());
    const byId = new Map(rows.map((r) => [r.transactionId, r]));
    expect(byId.get("mock-txn-purchase")?.excludedFromSpend).toBe(false);
    expect(byId.get("mock-txn-payment")?.excludedFromSpend).toBe(true);
  });

  it("rolls only the purchase into the snapshot spend and computes the score", async () => {
    const t = convexTest(schema, modules);
    const token = await linkAndSync(t);
    await t.action(api.plaid.syncTransactions, { token });

    const snapshot = await t.query(api.dashboard.snapshot, { token });
    // Purchase counts (42.5); the -150 payment is excluded; no refund noise.
    expect(snapshot.spend.monthToDate).toBe(42.5);
    expect(snapshot.spend.statementToDate).toBe(42.5);
    // Derived score: util 0.25→35*.4=14, near-term (25/500)*240=12→*.25=3 ⇒ 17.
    expect(snapshot.score.value).toBe(17);
    expect(snapshot.score.kind).toBe("debt_pressure");
    expect(snapshot.cards[0]?.spendMonthToDate).toBe(42.5);
  });

  it("is incremental: a second sync advances the cursor and applies nothing new", async () => {
    const t = convexTest(schema, modules);
    const token = await linkAndSync(t);
    await t.action(api.plaid.syncTransactions, { token });

    const cursorAfterFirst = await t.run(
      async (ctx) => (await ctx.db.query("plaidItems").first())?.transactionsCursor
    );
    expect(cursorAfterFirst).toBe("mock-cursor-done");

    const second = await t.action(api.plaid.syncTransactions, { token });
    expect(second.applied).toBe(0);
    const rows = await t.run((ctx) => ctx.db.query("transactions").collect());
    expect(rows).toHaveLength(2);
  });

  it("zeroes spend when an account has no transactions", async () => {
    const t = convexTest(schema, modules);
    const { token } = await t.mutation(api.auth.signUp, {
      email: "empty@example.com",
      password: "Password123"
    });
    await t.action(api.plaid.exchangePublicToken, { token, publicToken: "public-sandbox" });

    // Linked (accounts exist) but never synced → spend windows are zero.
    const snapshot = await t.query(api.dashboard.snapshot, { token });
    expect(snapshot.accountCount).toBe(1);
    expect(snapshot.spend).toEqual({ monthToDate: 0, statementToDate: 0 });
  });
});
