// @vitest-environment edge-runtime
/// <reference types="vite/client" />
import { convexTest } from "convex-test";
import { afterEach, beforeEach, describe, expect, it, vi } from "vitest";
import { api } from "./_generated/api.js";
import schema from "./schema.js";
import { generateMasterKey } from "./lib/encryption.js";

// Load every Convex module except test files into the in-memory backend.
const modules = import.meta.glob("./**/!(*.test).*s");

beforeEach(() => {
  process.env.ENCRYPTION_MASTER_KEY = generateMasterKey();
  // Force the gateway's mock path — no live Plaid calls from unit tests.
  delete process.env.PLAID_CLIENT_ID;
  delete process.env.PLAID_SECRET;
  vi.useFakeTimers();
  vi.setSystemTime(1_700_000_000_000);
});

afterEach(() => {
  vi.useRealTimers();
});

/** Sign up and link a (mock) Plaid item; returns the session token + item id. */
async function linkItem(t: ReturnType<typeof convexTest>, email: string) {
  const { token } = await t.mutation(api.auth.signUp, { email, password: "Password123" });
  const { itemId } = await t.action(api.plaid.exchangePublicToken, {
    token,
    publicToken: "public-sandbox-token"
  });
  return { token, itemId };
}

describe("public-token exchange + encryption (tasks 4.1/4.2)", () => {
  it("persists only ciphertext for the access token and renders the card", async () => {
    const t = convexTest(schema, modules);
    const { token } = await linkItem(t, "owner@example.com");

    const items = await t.run((ctx) => ctx.db.query("plaidItems").collect());
    expect(items).toHaveLength(1);
    const stored = items[0]!.accessToken;
    // Stored value is an envelope blob, never the plaintext token.
    expect(stored).toMatchObject({
      ciphertext: expect.any(String),
      iv: expect.any(String),
      wrappedKey: expect.any(String),
      keyIv: expect.any(String)
    });
    expect(JSON.stringify(stored)).not.toContain("mock-access-token");

    // Exchange auto-refreshes, so the dashboard already reflects the linked card.
    const snapshot = await t.query(api.dashboard.snapshot, { token });
    expect(snapshot.accountCount).toBe(1);
    expect(snapshot.cards[0]).toMatchObject({ name: "Mock linked credit card", currentBalance: 500 });
  });
});

describe("per-user isolation (task 4.6)", () => {
  it("user A cannot remove or read user B's item", async () => {
    const t = convexTest(schema, modules);
    const a = await linkItem(t, "a@example.com");
    const b = await linkItem(t, "b@example.com");

    // A tries to remove B's item id → rejected (ownership check).
    await expect(
      t.action(api.plaid.removeItem, { token: a.token, itemId: b.itemId })
    ).rejects.toThrow(/not found/i);

    // B's data is untouched; A only ever sees its own card.
    const bSnapshot = await t.query(api.dashboard.snapshot, { token: b.token });
    expect(bSnapshot.accountCount).toBe(1);
    const allItems = await t.run((ctx) => ctx.db.query("plaidItems").collect());
    expect(allItems).toHaveLength(2);
  });
});

describe("single-item unlink (task 4.4)", () => {
  it("removeItem deletes the item, its accounts, and their transactions", async () => {
    const t = convexTest(schema, modules);
    const { token, itemId } = await linkItem(t, "unlink@example.com");

    // Seed a transaction on the linked account so the cascade is observable.
    const account = await t.run((ctx) => ctx.db.query("accounts").first());
    await t.run((ctx) =>
      ctx.db.insert("transactions", {
        userId: account!.userId,
        accountId: account!.accountId,
        transactionId: "txn-1",
        amount: 42,
        date: "2026-06-01",
        name: "coffee",
        pending: false,
        excludedFromSpend: false
      })
    );

    await t.action(api.plaid.removeItem, { token, itemId });

    expect(await t.run((ctx) => ctx.db.query("plaidItems").collect())).toHaveLength(0);
    expect(await t.run((ctx) => ctx.db.query("accounts").collect())).toHaveLength(0);
    expect(await t.run((ctx) => ctx.db.query("transactions").collect())).toHaveLength(0);
  });
});

describe("account-deletion cascade (task 4.4)", () => {
  it("deleteAccount wipes all user data and invalidates the session", async () => {
    const t = convexTest(schema, modules);
    const { token } = await linkItem(t, "gone@example.com");

    await t.action(api.plaid.deleteAccount, { token });

    expect(await t.run((ctx) => ctx.db.query("users").collect())).toHaveLength(0);
    expect(await t.run((ctx) => ctx.db.query("plaidItems").collect())).toHaveLength(0);
    expect(await t.run((ctx) => ctx.db.query("accounts").collect())).toHaveLength(0);
    expect(await t.run((ctx) => ctx.db.query("sessions").collect())).toHaveLength(0);
    // The old token no longer resolves to a user.
    expect(await t.query(api.auth.me, { token })).toBeNull();
  });
});
