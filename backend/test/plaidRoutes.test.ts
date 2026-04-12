import { describe, expect, it, beforeEach } from "vitest";
import Fastify from "fastify";
import { registerPlaidRoutes } from "../src/routes/plaid.js";
import type { PlaidGateway, PlaidTokenExchangeResult } from "../src/services/plaid/plaidClient.js";
import type { PlaidItemStore } from "../src/store/plaidItemStore.js";
import type { PlaidLinkedItem } from "../src/domain/types.js";

class StubPlaidGateway implements PlaidGateway {
  async createLinkToken(input: { userId: string }) {
    return {
      provider: "plaid" as const,
      mode: "live" as const,
      linkToken: `link-token-${input.userId}`,
      expiration: new Date(Date.now() + 30 * 60 * 1000).toISOString(),
    };
  }

  async createUpdateModeLinkToken(item: PlaidLinkedItem, userId: string) {
    return {
      provider: "plaid" as const,
      mode: "live" as const,
      linkToken: `update-token-${item.itemId}-${userId}`,
      expiration: new Date(Date.now() + 30 * 60 * 1000).toISOString(),
    };
  }

  async exchangePublicToken(input: { userId: string; publicToken: string }): Promise<PlaidTokenExchangeResult> {
    return {
      provider: "plaid",
      mode: "live",
      accessToken: `access-${input.publicToken}`,
      itemId: `item-${input.publicToken}`,
      institutionId: "ins_chase",
      institutionName: "Chase",
      linkedAt: new Date().toISOString(),
    };
  }

  async getConnectedInstitution(item: PlaidLinkedItem) {
    return {
      id: item.itemId,
      displayName: item.institutionName ?? "Chase",
      issuerName: "Chase Sapphire",
      provider: "plaid" as const,
      syncState: "live" as const,
      lastSuccessfulRefresh: new Date().toISOString(),
      currencyCode: "USD",
      accounts: [
        {
          id: "acc-1",
          displayName: "Chase Sapphire",
          kind: "credit_card" as const,
          currentBalance: 1500,
          statementBalance: 1200,
          minimumDue: 35,
          dueDate: new Date(Date.now() + 14 * 86_400_000).toISOString(),
          creditLimit: 10000,
          updatedAt: new Date().toISOString(),
          currencyCode: "USD",
          overdue: false,
        },
      ],
    };
  }

  async getTransactions() {
    return [
      { id: "txn-1", accountId: "acc-1", amount: 42.5, currencyCode: "USD", description: "Coffee", merchantName: "Starbucks", timestamp: new Date().toISOString() },
    ];
  }

  async getAccounts() {
    return [{
      account_id: "acc-1",
      balances: { current: 1500, limit: 10000, iso_currency_code: "USD", unofficial_currency_code: null },
      mask: "1234",
      name: "Chase Sapphire",
      official_name: "Chase Sapphire Reserve",
      subtype: "credit card",
      type: "credit",
    }];
  }

  async removeItem() {
    return { requestId: "req-1" };
  }

  async getItem() {
    return {
      item: { institution_id: "ins_chase", item_id: "item-1", error: null },
      status: { transactions: { last_successful_update: new Date().toISOString() } },
    };
  }
}

class StubPlaidItemStore implements PlaidItemStore {
  private items = new Map<string, PlaidLinkedItem>();

  async saveLinkedItem(item: PlaidLinkedItem) {
    this.items.set(item.itemId, item);
  }

  async getLinkedItems(userId: string) {
    return [...this.items.values()].filter((i) => i.userId === userId);
  }
}

async function buildTestApp() {
  const app = Fastify({ logger: false });
  const plaidGateway = new StubPlaidGateway();
  const plaidItemStore = new StubPlaidItemStore();

  await registerPlaidRoutes(app, {
    plaidGateway,
    plaidItemStore,
    transactionStore: null,
  });

  return { app, plaidItemStore };
}

describe("POST /v1/plaid/link-token", () => {
  it("returns a link token for a valid user", async () => {
    const { app } = await buildTestApp();
    const response = await app.inject({
      method: "POST",
      url: "/v1/plaid/link-token",
      payload: { userId: "user-1" },
    });

    expect(response.statusCode).toBe(200);
    const body = response.json();
    expect(body.linkToken).toBe("link-token-user-1");
    expect(body.provider).toBe("plaid");
  });
});

describe("POST /v1/plaid/update-mode/link-token", () => {
  it("returns update mode link token for existing item", async () => {
    const { app, plaidItemStore } = await buildTestApp();
    await plaidItemStore.saveLinkedItem({
      userId: "user-1",
      accessToken: "access-1",
      itemId: "item-1",
      institutionId: "ins_chase",
      institutionName: "Chase",
      linkedAt: new Date().toISOString(),
    });

    const response = await app.inject({
      method: "POST",
      url: "/v1/plaid/update-mode/link-token",
      payload: { userId: "user-1", itemId: "item-1" },
    });

    expect(response.statusCode).toBe(200);
    const body = response.json();
    expect(body.linkToken).toBe("update-token-item-1-user-1");
  });

  it("returns error for non-existent item", async () => {
    const { app } = await buildTestApp();
    const response = await app.inject({
      method: "POST",
      url: "/v1/plaid/update-mode/link-token",
      payload: { userId: "user-1", itemId: "nonexistent" },
    });

    expect(response.statusCode).toBe(200);
    expect(response.json().error).toBe("Item not found");
  });
});

describe("POST /v1/plaid/public-token/exchange", () => {
  it("exchanges public token and returns item details", async () => {
    const { app } = await buildTestApp();
    const response = await app.inject({
      method: "POST",
      url: "/v1/plaid/public-token/exchange",
      payload: { userId: "user-1", publicToken: "public-test" },
    });

    expect(response.statusCode).toBe(200);
    const body = response.json();
    expect(body.itemId).toBe("item-public-test");
    expect(body.institutionId).toBe("ins_chase");
    expect(body.institutionName).toBe("Chase");
    expect(body.linkedAt).toBeDefined();
  });
});

describe("GET /v1/plaid/items", () => {
  it("returns linked items for a user", async () => {
    const { app, plaidItemStore } = await buildTestApp();
    await plaidItemStore.saveLinkedItem({
      userId: "user-1",
      accessToken: "access-1",
      itemId: "item-1",
      institutionId: "ins_chase",
      institutionName: "Chase",
      linkedAt: "2026-01-01T00:00:00.000Z",
    });

    const response = await app.inject({
      method: "GET",
      url: "/v1/plaid/items",
      query: { userId: "user-1" },
    });

    expect(response.statusCode).toBe(200);
    const items = response.json();
    expect(items).toHaveLength(1);
    expect(items[0].itemId).toBe("item-1");
    expect(items[0].institutionName).toBe("Chase");
  });

  it("returns empty array for unknown user", async () => {
    const { app } = await buildTestApp();
    const response = await app.inject({
      method: "GET",
      url: "/v1/plaid/items",
      query: { userId: "unknown" },
    });

    expect(response.statusCode).toBe(200);
    expect(response.json()).toEqual([]);
  });
});

describe("GET /v1/plaid/accounts", () => {
  it("returns accounts for linked items", async () => {
    const { app, plaidItemStore } = await buildTestApp();
    await plaidItemStore.saveLinkedItem({
      userId: "user-1",
      accessToken: "access-1",
      itemId: "item-1",
      institutionId: "ins_chase",
      institutionName: "Chase",
      linkedAt: new Date().toISOString(),
    });

    const response = await app.inject({
      method: "GET",
      url: "/v1/plaid/accounts",
      query: { userId: "user-1" },
    });

    expect(response.statusCode).toBe(200);
    const accounts = response.json();
    expect(accounts).toHaveLength(1);
    expect(accounts[0].displayName).toBe("Chase Sapphire");
  });
});

describe("GET /v1/plaid/transactions", () => {
  it("returns transactions for linked items", async () => {
    const { app, plaidItemStore } = await buildTestApp();
    await plaidItemStore.saveLinkedItem({
      userId: "user-1",
      accessToken: "access-1",
      itemId: "item-1",
      institutionId: "ins_chase",
      institutionName: "Chase",
      linkedAt: new Date().toISOString(),
    });

    const response = await app.inject({
      method: "GET",
      url: "/v1/plaid/transactions",
      query: { userId: "user-1", startDate: "2026-01-01", endDate: "2026-04-12" },
    });

    expect(response.statusCode).toBe(200);
    const txns = response.json();
    expect(txns).toHaveLength(1);
    expect(txns[0].description).toBe("Coffee");
  });
});

describe("POST /v1/plaid/item/remove", () => {
  it("removes an existing linked item", async () => {
    const { app, plaidItemStore } = await buildTestApp();
    await plaidItemStore.saveLinkedItem({
      userId: "user-1",
      accessToken: "access-1",
      itemId: "item-1",
      institutionId: "ins_chase",
      institutionName: "Chase",
      linkedAt: new Date().toISOString(),
    });

    const response = await app.inject({
      method: "POST",
      url: "/v1/plaid/item/remove",
      payload: { userId: "user-1", itemId: "item-1" },
    });

    expect(response.statusCode).toBe(200);
    expect(response.json().removed).toBe(true);
  });

  it("returns error for non-existent item", async () => {
    const { app } = await buildTestApp();
    const response = await app.inject({
      method: "POST",
      url: "/v1/plaid/item/remove",
      payload: { userId: "user-1", itemId: "nonexistent" },
    });

    expect(response.statusCode).toBe(200);
    expect(response.json().removed).toBe(false);
  });
});

describe("POST /v1/plaid/webhook", () => {
  it("classifies and logs transaction webhooks", async () => {
    const { app } = await buildTestApp();
    const response = await app.inject({
      method: "POST",
      url: "/v1/plaid/webhook",
      payload: {
        webhook_type: "TRANSACTIONS",
        webhook_code: "DEFAULT_UPDATE",
        item_id: "item-1",
      },
    });

    expect(response.statusCode).toBe(200);
    const body = response.json();
    expect(body.ok).toBe(true);
    expect(body.action).toBe("sync_transactions");
  });

  it("classifies reauth_required webhooks", async () => {
    const { app } = await buildTestApp();
    const response = await app.inject({
      method: "POST",
      url: "/v1/plaid/webhook",
      payload: {
        webhook_type: "ITEM",
        webhook_code: "LOGIN_REQUIRED",
        item_id: "item-1",
      },
    });

    expect(response.statusCode).toBe(200);
    expect(response.json().action).toBe("reauth_required");
  });

  it("rejects invalid webhook payloads", async () => {
    const { app } = await buildTestApp();
    const response = await app.inject({
      method: "POST",
      url: "/v1/plaid/webhook",
      payload: { foo: "bar" },
    });

    expect(response.statusCode).toBe(200);
    expect(response.json().ok).toBe(false);
  });
});
