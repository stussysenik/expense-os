import { ConvexError, v } from "convex/values";
import {
  action,
  internalAction,
  internalMutation,
  internalQuery,
  type ActionCtx
} from "./_generated/server.js";
import { internal } from "./_generated/api.js";
import type { Id } from "./_generated/dataModel.js";
import { requireAssuredSession } from "./auth.js";
import { decryptSecret, encryptSecret, type EncryptedBlob } from "./lib/encryption.js";
import * as plaid from "./lib/plaidClient.js";
import { projectAccounts } from "./lib/plaidProjection.js";
import { isPaymentOrTransfer } from "./lib/spend.js";

// 24-month transaction retention (build-secure-finance-hub task 5.1).
const RETENTION_MONTHS = 24;

/**
 * Convex port of the Fastify Plaid surface (build-secure-finance-hub Phase 4).
 *
 * Plaid is reached from V8 actions via `fetch` (design.md D2a). Access tokens are
 * envelope-encrypted (lib/encryption.ts) before any row is written and decrypted
 * only transiently inside an action immediately before a Plaid call — they never
 * reach the client and are never logged. Every action authenticates through
 * `requireAssuredSession` (aal2 when 2FA is on) and scopes all reads/writes to that
 * user, so user A can never touch user B's items. The reactive `dashboard:snapshot`
 * query reads the `accounts` rows these actions write.
 */

const encryptedBlob = v.object({
  ciphertext: v.string(),
  iv: v.string(),
  wrappedKey: v.string(),
  keyIv: v.string()
});

const projectedAccount = v.object({
  accountId: v.string(),
  name: v.string(),
  kind: v.string(),
  currentBalance: v.optional(v.number()),
  statementBalance: v.optional(v.number()),
  minimumDue: v.optional(v.number()),
  dueDate: v.optional(v.string()),
  creditLimit: v.optional(v.number()),
  currencyCode: v.optional(v.string()),
  overdue: v.optional(v.boolean()),
  lastStatementDate: v.optional(v.string())
});

// ---------------------------------------------------------------------------
// Internal data helpers (db access; not callable from clients).
// ---------------------------------------------------------------------------

/** Resolve a bearer token to its user id, enforcing the financial-data assurance gate. */
export const authedUserId = internalQuery({
  args: { token: v.string() },
  handler: async (ctx, { token }) => {
    const { user } = await requireAssuredSession(ctx, token);
    return user._id;
  }
});

export const listItems = internalQuery({
  args: { userId: v.id("users") },
  handler: async (ctx, { userId }) =>
    ctx.db
      .query("plaidItems")
      .withIndex("by_user", (q) => q.eq("userId", userId))
      .collect()
});

export const getItem = internalQuery({
  args: { userId: v.id("users"), itemId: v.string() },
  handler: async (ctx, { userId, itemId }) => {
    const item = await ctx.db
      .query("plaidItems")
      .withIndex("by_item", (q) => q.eq("itemId", itemId))
      .first();
    // Ownership check: never hand back another user's item.
    return item && item.userId === userId ? item : null;
  }
});

export const saveItem = internalMutation({
  args: {
    userId: v.id("users"),
    itemId: v.string(),
    institutionId: v.string(),
    institutionName: v.optional(v.string()),
    accessToken: encryptedBlob
  },
  handler: async (ctx, args) => {
    const existing = await ctx.db
      .query("plaidItems")
      .withIndex("by_item", (q) => q.eq("itemId", args.itemId))
      .first();

    if (existing) {
      if (existing.userId !== args.userId) {
        throw new ConvexError("Item is linked to another account.");
      }
      // Re-link: rotate the stored access token + institution metadata.
      await ctx.db.patch(existing._id, {
        accessToken: args.accessToken,
        institutionId: args.institutionId,
        institutionName: args.institutionName
      });
      return;
    }

    await ctx.db.insert("plaidItems", {
      userId: args.userId,
      itemId: args.itemId,
      institutionId: args.institutionId,
      institutionName: args.institutionName,
      accessToken: args.accessToken,
      linkedAt: Date.now()
    });
  }
});

export const writeAccounts = internalMutation({
  args: {
    userId: v.id("users"),
    itemId: v.string(),
    accounts: v.array(projectedAccount)
  },
  handler: async (ctx, { userId, itemId, accounts }) => {
    const existing = (
      await ctx.db
        .query("accounts")
        .withIndex("by_user", (q) => q.eq("userId", userId))
        .collect()
    ).filter((a) => a.itemId === itemId);
    const byAccountId = new Map(existing.map((a) => [a.accountId, a]));
    const seen = new Set<string>();
    const now = Date.now();

    for (const account of accounts) {
      seen.add(account.accountId);
      const row = byAccountId.get(account.accountId);
      const fields = { ...account, userId, itemId, updatedAt: now };
      if (row) {
        await ctx.db.patch(row._id, fields);
      } else {
        await ctx.db.insert("accounts", fields);
      }
    }

    // Drop accounts that Plaid no longer returns (closed/removed cards).
    for (const row of existing) {
      if (!seen.has(row.accountId)) await ctx.db.delete(row._id);
    }
  }
});

/** Delete one item plus its accounts and their transactions (single-item unlink). */
export const deleteItemData = internalMutation({
  args: { userId: v.id("users"), itemId: v.string() },
  handler: async (ctx, { userId, itemId }) => {
    const accounts = (
      await ctx.db
        .query("accounts")
        .withIndex("by_user", (q) => q.eq("userId", userId))
        .collect()
    ).filter((a) => a.itemId === itemId);

    for (const account of accounts) {
      const txns = await ctx.db
        .query("transactions")
        .withIndex("by_account", (q) => q.eq("accountId", account.accountId))
        .collect();
      for (const txn of txns) await ctx.db.delete(txn._id);
      await ctx.db.delete(account._id);
    }

    const item = await ctx.db
      .query("plaidItems")
      .withIndex("by_item", (q) => q.eq("itemId", itemId))
      .first();
    if (item && item.userId === userId) await ctx.db.delete(item._id);
  }
});

/** Hard-delete every row owned by a user, plus the user itself (account-deletion cascade). */
export const purgeUser = internalMutation({
  args: { userId: v.id("users") },
  handler: async (ctx, { userId }) => {
    const user = await ctx.db.get(userId);
    const ownedTables = [
      "plaidItems",
      "accounts",
      "transactions",
      "sessions",
      "recoveryCodes",
      "authTokens"
    ] as const;

    for (const table of ownedTables) {
      const rows = await ctx.db
        .query(table)
        .withIndex("by_user", (q) => q.eq("userId", userId))
        .collect();
      for (const row of rows) await ctx.db.delete(row._id);
    }

    if (user) {
      // authAttempts is keyed by string, not userId — clear the two known keys.
      for (const key of [`signin:${user.email}`, `totp:${userId}`]) {
        const attempt = await ctx.db
          .query("authAttempts")
          .withIndex("by_key", (q) => q.eq("key", key))
          .first();
        if (attempt) await ctx.db.delete(attempt._id);
      }
      await ctx.db.delete(userId);
    }
  }
});

// ---------------------------------------------------------------------------
// Shared action flow.
// ---------------------------------------------------------------------------

/** Fetch fresh balances/liabilities for every linked item and project them into `accounts`. */
async function refreshItemsForUser(ctx: ActionCtx, userId: Id<"users">): Promise<number> {
  const items = await ctx.runQuery(internal.plaid.listItems, { userId });
  for (const item of items) {
    const accessToken = await decryptSecret(item.accessToken);
    const data = await plaid.fetchItemData(accessToken);
    const accounts = projectAccounts(data.balances, data.liabilities);
    await ctx.runMutation(internal.plaid.writeAccounts, {
      userId,
      itemId: item.itemId,
      accounts
    });
  }
  return items.length;
}

// ---------------------------------------------------------------------------
// Public actions (client-facing; all authenticate first).
// ---------------------------------------------------------------------------

export const createLinkToken = action({
  args: { token: v.string() },
  handler: async (ctx, { token }) => {
    const userId = await ctx.runQuery(internal.plaid.authedUserId, { token });
    const result = await plaid.createLinkToken(userId);
    return { linkToken: result.linkToken, expiration: result.expiration, mode: result.mode };
  }
});

// ---------------------------------------------------------------------------
// Plaid Layer — phone-number login. `createLayerSession` and `loginWithLayer`
// are authless: they ARE the sign-in path. Layer verifies the phone via Plaid's
// own OTP, so a returned phone number authenticates the user (see auth.ts).
// ---------------------------------------------------------------------------

export const createLayerSession = action({
  args: {},
  handler: async () => {
    // Opaque id for this Layer session; the real user is resolved by phone after.
    const clientUserId = crypto.randomUUID();
    const result = await plaid.createLayerSession(clientUserId);
    return { linkToken: result.linkToken, expiration: result.expiration };
  }
});

export const loginWithLayer = action({
  args: { publicToken: v.string() },
  handler: async (ctx, { publicToken }): Promise<{ token: string; displayName: string }> => {
    const session = await plaid.getUserAccountSession(publicToken);
    if (!session.phoneNumber) {
      throw new ConvexError("Plaid Layer did not return a verified phone number.");
    }

    const { token, userId, displayName } = await ctx.runMutation(internal.auth.upsertLayerUser, {
      phoneNumber: session.phoneNumber,
      identity: session.identity
    });

    // Persist each Layer-linked Item. Layer already provides the access token, so
    // there is no public-token exchange — we only look up the institution.
    for (const item of session.items) {
      const institution = await plaid.itemInstitution(item.accessToken);
      const accessToken = await encryptSecret(item.accessToken);
      await ctx.runMutation(internal.plaid.saveItem, {
        userId,
        itemId: item.itemId,
        institutionId: institution.institutionId,
        institutionName: institution.institutionName,
        accessToken
      });
    }

    // Pull balances so the dashboard is populated the moment login completes.
    if (session.items.length > 0) await refreshItemsForUser(ctx, userId);

    return { token, displayName };
  }
});

export const exchangePublicToken = action({
  args: { token: v.string(), publicToken: v.string() },
  handler: async (ctx, { token, publicToken }) => {
    const userId = await ctx.runQuery(internal.plaid.authedUserId, { token });
    const result = await plaid.exchangePublicToken(userId, publicToken);

    const accessToken = await encryptSecret(result.accessToken);
    await ctx.runMutation(internal.plaid.saveItem, {
      userId,
      itemId: result.itemId,
      institutionId: result.institutionId,
      institutionName: result.institutionName,
      accessToken
    });

    // Pull balances right away so the new card appears without a manual refresh.
    await refreshItemsForUser(ctx, userId);

    return { itemId: result.itemId, institutionName: result.institutionName ?? null };
  }
});

export const refresh = action({
  args: { token: v.string() },
  handler: async (ctx, { token }) => {
    const userId = await ctx.runQuery(internal.plaid.authedUserId, { token });
    const refreshed = await refreshItemsForUser(ctx, userId);
    return { refreshed };
  }
});

export const removeItem = action({
  args: { token: v.string(), itemId: v.string() },
  handler: async (ctx, { token, itemId }) => {
    const userId = await ctx.runQuery(internal.plaid.authedUserId, { token });
    const item = await ctx.runQuery(internal.plaid.getItem, { userId, itemId });
    if (!item) throw new ConvexError("Item not found.");

    const accessToken = await decryptSecret(item.accessToken);
    // Best-effort unlink at Plaid; we wipe local data regardless of the result.
    await plaid.removeItem(accessToken).catch(() => undefined);
    await ctx.runMutation(internal.plaid.deleteItemData, { userId, itemId });

    return { ok: true };
  }
});

export const deleteAccount = action({
  args: { token: v.string() },
  handler: async (ctx, { token }) => {
    const userId = await ctx.runQuery(internal.plaid.authedUserId, { token });
    const items = await ctx.runQuery(internal.plaid.listItems, { userId });

    // Unlink every Plaid item before purging — satisfies the ≤24h unlink commitment.
    for (const item of items) {
      const accessToken = await decryptSecret(item.accessToken);
      await plaid.removeItem(accessToken).catch(() => undefined);
    }

    await ctx.runMutation(internal.plaid.purgeUser, { userId });
    return { ok: true };
  }
});

// ---------------------------------------------------------------------------
// Transactions sync (task 5.1) + webhook-driven refresh (task 5.2).
// ---------------------------------------------------------------------------

const syncedTransaction = v.object({
  transactionId: v.string(),
  accountId: v.string(),
  amount: v.number(),
  isoCurrencyCode: v.optional(v.string()),
  date: v.string(),
  name: v.string(),
  category: v.optional(v.array(v.string())),
  pfcPrimary: v.optional(v.string()),
  pending: v.boolean()
});

/** Look up an item by Plaid's `item_id` (used by the server-trusted webhook path). */
export const itemByItemId = internalQuery({
  args: { itemId: v.string() },
  handler: async (ctx, { itemId }) =>
    ctx.db
      .query("plaidItems")
      .withIndex("by_item", (q) => q.eq("itemId", itemId))
      .first()
});

/**
 * Persist one sync delta: upsert added/modified by `transactionId` (classifying
 * payments/transfers as excluded), delete removed, advance the item cursor, and
 * enforce 24-month retention.
 */
export const applyTransactionSync = internalMutation({
  args: {
    userId: v.id("users"),
    itemId: v.string(),
    added: v.array(syncedTransaction),
    modified: v.array(syncedTransaction),
    removed: v.array(v.string()),
    cursor: v.string()
  },
  handler: async (ctx, { userId, itemId, added, modified, removed, cursor }) => {
    for (const txn of [...added, ...modified]) {
      const fields = {
        userId,
        accountId: txn.accountId,
        transactionId: txn.transactionId,
        amount: txn.amount,
        isoCurrencyCode: txn.isoCurrencyCode,
        date: txn.date,
        name: txn.name,
        category: txn.category,
        pending: txn.pending,
        excludedFromSpend: isPaymentOrTransfer({
          category: txn.category,
          pfcPrimary: txn.pfcPrimary
        })
      };
      const existing = await ctx.db
        .query("transactions")
        .withIndex("by_transaction", (q) => q.eq("transactionId", txn.transactionId))
        .first();
      // Defense-in-depth: never touch a row owned by another user (Plaid ids are
      // globally unique, so this should never fire — but don't rely on that).
      if (existing && existing.userId !== userId) continue;
      if (existing) {
        await ctx.db.patch(existing._id, fields);
      } else {
        await ctx.db.insert("transactions", fields);
      }
    }

    for (const transactionId of removed) {
      const existing = await ctx.db
        .query("transactions")
        .withIndex("by_transaction", (q) => q.eq("transactionId", transactionId))
        .first();
      if (existing && existing.userId === userId) await ctx.db.delete(existing._id);
    }

    // Advance the cursor so the next sync is incremental.
    const item = await ctx.db
      .query("plaidItems")
      .withIndex("by_item", (q) => q.eq("itemId", itemId))
      .first();
    if (item) await ctx.db.patch(item._id, { transactionsCursor: cursor });

    // Retention: drop anything older than 24 months for this user.
    const cutoff = new Date(Date.now());
    cutoff.setUTCMonth(cutoff.getUTCMonth() - RETENTION_MONTHS);
    const cutoffDate = cutoff.toISOString().slice(0, 10);
    const stale = await ctx.db
      .query("transactions")
      .withIndex("by_user_and_date", (q) => q.eq("userId", userId).lt("date", cutoffDate))
      .collect();
    for (const row of stale) await ctx.db.delete(row._id);
  }
});

/** Page through `/transactions/sync` for one item and persist the deltas. */
async function syncOneItem(
  ctx: ActionCtx,
  item: {
    userId: Id<"users">;
    itemId: string;
    transactionsCursor?: string;
    accessToken: EncryptedBlob;
  }
): Promise<number> {
  const accessToken = await decryptSecret(item.accessToken);
  let cursor = item.transactionsCursor;
  let applied = 0;

  // Bound the loop defensively; Plaid pages are <=250 and converge quickly.
  for (let page = 0; page < 50; page++) {
    const result = await plaid.transactionsSync(accessToken, cursor);
    const normalize = (t: plaid.PlaidTransaction) => ({
      transactionId: t.transaction_id,
      accountId: t.account_id,
      amount: t.amount,
      isoCurrencyCode: t.iso_currency_code ?? undefined,
      date: t.date,
      name: t.name,
      category: t.category ?? undefined,
      pfcPrimary: t.personal_finance_category?.primary ?? undefined,
      pending: t.pending
    });

    await ctx.runMutation(internal.plaid.applyTransactionSync, {
      userId: item.userId,
      itemId: item.itemId,
      added: result.added.map(normalize),
      modified: result.modified.map(normalize),
      removed: result.removed,
      cursor: result.nextCursor
    });

    applied += result.added.length + result.modified.length + result.removed.length;
    cursor = result.nextCursor;
    if (!result.hasMore) break;
  }

  return applied;
}

export const syncTransactions = action({
  args: { token: v.string() },
  handler: async (ctx, { token }) => {
    const userId = await ctx.runQuery(internal.plaid.authedUserId, { token });
    const items = await ctx.runQuery(internal.plaid.listItems, { userId });
    let applied = 0;
    for (const item of items) applied += await syncOneItem(ctx, item);
    return { applied };
  }
});

/** Webhook-triggered sync for a single item (no user token — server-trusted path). */
export const syncItemByWebhook = internalAction({
  args: { itemId: v.string() },
  handler: async (ctx, { itemId }): Promise<{ applied: number }> => {
    const item = await ctx.runQuery(internal.plaid.itemByItemId, { itemId });
    if (!item) return { applied: 0 };
    return { applied: await syncOneItem(ctx, item) };
  }
});
