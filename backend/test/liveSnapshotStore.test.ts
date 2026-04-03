import { afterAll, describe, expect, it } from "vitest";
import { buildApp } from "../src/app.js";
import type {
  ConnectedInstitution,
  LinkTokenRequest,
  LinkTokenResponse,
  PlaidLinkedItem,
  PublicTokenExchangeRequest
} from "../src/domain/types.js";
import type { PlaidGateway, PlaidTokenExchangeResult } from "../src/services/plaid/plaidClient.js";

class FakePlaidGateway implements PlaidGateway {
  async createLinkToken(input: LinkTokenRequest): Promise<LinkTokenResponse> {
    return {
      provider: "plaid",
      mode: "live",
      linkToken: `link-token-${input.userId}`,
      expiration: "2026-04-03T12:30:00.000Z"
    };
  }

  async exchangePublicToken(input: PublicTokenExchangeRequest): Promise<PlaidTokenExchangeResult> {
    return {
      provider: "plaid",
      mode: "live",
      accessToken: `access-${input.userId}`,
      itemId: "item_live_1",
      institutionId: "ins_amex",
      institutionName: "American Express",
      linkedAt: "2026-04-03T12:00:00.000Z"
    };
  }

  async getConnectedInstitution(item: PlaidLinkedItem): Promise<ConnectedInstitution> {
    return {
      id: item.itemId,
      displayName: item.institutionName ?? "American Express",
      issuerName: "American Express Gold Card",
      provider: "plaid",
      syncState: "live",
      lastSuccessfulRefresh: "2026-04-03T12:04:00.000Z",
      currencyCode: "USD",
      accounts: [
        {
          id: "amex_gold",
          displayName: "American Express Gold Card",
          kind: "charge_card",
          currentBalance: 2481.2,
          statementBalance: 2264.12,
          minimumDue: 120,
          dueDate: "2026-04-07T00:00:00.000Z",
          updatedAt: "2026-04-03T12:04:00.000Z",
          currencyCode: "USD",
          overdue: false
        }
      ]
    };
  }
}

describe("live Plaid snapshot preference", () => {
  const appPromise = buildApp({ plaidGateway: new FakePlaidGateway() });

  afterAll(async () => {
    const app = await appPromise;
    await app.close();
  });

  it("switches a user from mock to linked live data after public token exchange", async () => {
    const app = await appPromise;

    const beforeExchange = await app.inject({
      method: "GET",
      url: "/v1/users/live-user/snapshot"
    });

    expect(beforeExchange.statusCode).toBe(200);
    expect(beforeExchange.json().rollup.totalOwedNow).toBe(4778.29);

    const exchange = await app.inject({
      method: "POST",
      url: "/v1/plaid/public-token/exchange",
      payload: {
        userId: "live-user",
        publicToken: "public-sandbox-token"
      }
    });

    expect(exchange.statusCode).toBe(200);
    expect(exchange.json()).toMatchObject({
      itemId: "item_live_1",
      institutionId: "ins_amex",
      institutionName: "American Express"
    });
    expect(exchange.json().accessToken).toBeUndefined();

    const snapshot = await app.inject({
      method: "GET",
      url: "/v1/users/live-user/snapshot"
    });

    expect(snapshot.statusCode).toBe(200);
    expect(snapshot.json()).toMatchObject({
      userId: "live-user",
      rollup: {
        totalOwedNow: 2481.2,
        dueWithinSevenDays: 120,
        dueWithinThirtyDays: 120,
        institutionCount: 1,
        accountCount: 1
      },
      institutions: [
        {
          displayName: "American Express",
          issuerName: "American Express Gold Card",
          accounts: [
            {
              displayName: "American Express Gold Card",
              statementBalance: 2264.12,
              minimumDue: 120,
              dueDate: "2026-04-07T00:00:00.000Z"
            }
          ]
        }
      ]
    });
  });
});
