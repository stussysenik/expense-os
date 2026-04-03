import { env, hasPlaidCredentials } from "../../config/env.js";
import type {
  ConnectedInstitution,
  LinkTokenRequest,
  LinkTokenResponse,
  PlaidLinkedItem,
  PublicTokenExchangeRequest,
  PublicTokenExchangeResponse
} from "../../domain/types.js";
import type {
  PlaidAccountBalance,
  PlaidCreditLiability,
  PlaidItemStatus
} from "./plaidProjection.js";
import { toConnectedInstitution } from "./plaidProjection.js";

export interface PlaidGateway {
  createLinkToken(input: LinkTokenRequest): Promise<LinkTokenResponse>;
  exchangePublicToken(input: PublicTokenExchangeRequest): Promise<PlaidTokenExchangeResult>;
  getConnectedInstitution(item: PlaidLinkedItem): Promise<ConnectedInstitution>;
}

export interface PlaidTokenExchangeResult extends PublicTokenExchangeResponse {
  accessToken: string;
}

const plaidBaseURLs = {
  sandbox: "https://sandbox.plaid.com",
  development: "https://development.plaid.com",
  production: "https://production.plaid.com"
} as const;

export function buildLinkTokenCreateBody(input: LinkTokenRequest): Record<string, unknown> {
  const body: Record<string, unknown> = {
    client_name: "ExpenseOS",
    language: "en",
    country_codes: ["US"],
    products: ["transactions"],
    required_if_supported_products: ["liabilities"],
    user: {
      client_user_id: input.userId
    }
  };

  if (env.PLAID_WEBHOOK_URL) {
    body.webhook = env.PLAID_WEBHOOK_URL;
  }

  if (env.PLAID_REDIRECT_URI) {
    body.redirect_uri = env.PLAID_REDIRECT_URI;
  }

  return body;
}

function buildLinkTokenCreateBodyWithoutRedirect(input: LinkTokenRequest): Record<string, unknown> {
  const body = buildLinkTokenCreateBody(input);
  delete body.redirect_uri;
  return body;
}

export function shouldRetryLinkTokenWithoutRedirect(error: unknown): boolean {
  const message = error instanceof Error ? error.message : String(error);
  return message.includes("Plaid request failed (400):")
    && message.includes("\"error_code\": \"INVALID_FIELD\"")
    && message.includes("OAuth redirect URI must be configured");
}

class MockPlaidGateway implements PlaidGateway {
  async createLinkToken(input: LinkTokenRequest): Promise<LinkTokenResponse> {
    return {
      provider: "plaid",
      mode: "mock",
      linkToken: `mock-link-token-${input.userId}`,
      expiration: new Date(Date.now() + 30 * 60 * 1000).toISOString(),
      redirectUri: env.PLAID_REDIRECT_URI
    };
  }

  async exchangePublicToken(input: PublicTokenExchangeRequest): Promise<PlaidTokenExchangeResult> {
    const linkedAt = new Date().toISOString();
    return {
      provider: "plaid",
      mode: "mock",
      accessToken: `mock-access-token-${input.userId}`,
      itemId: "mock-item-id",
      institutionId: "ins_mock_plaid",
      institutionName: "Mock Plaid",
      linkedAt
    };
  }

  async getConnectedInstitution(item: PlaidLinkedItem): Promise<ConnectedInstitution> {
    return {
      id: item.itemId,
      displayName: item.institutionName ?? "Mock Plaid",
      issuerName: "Mock linked card",
      provider: "plaid",
      syncState: "live",
      lastSuccessfulRefresh: new Date().toISOString(),
      currencyCode: "USD",
      accounts: [
        {
          id: `${item.itemId}-card`,
          displayName: "Mock linked credit card",
          kind: "credit_card",
          currentBalance: 500,
          statementBalance: 450,
          minimumDue: 25,
          dueDate: new Date(Date.now() + 7 * 86_400_000).toISOString(),
          creditLimit: 2000,
          updatedAt: new Date().toISOString(),
          currencyCode: "USD",
          overdue: false
        }
      ]
    };
  }
}

class HttpPlaidGateway implements PlaidGateway {
  private readonly baseURL = plaidBaseURLs[env.PLAID_ENV];

  async createLinkToken(input: LinkTokenRequest): Promise<LinkTokenResponse> {
    const body = buildLinkTokenCreateBody(input);

    try {
      const response = await this.request<{
        link_token: string;
        expiration: string;
      }>("/link/token/create", body);

      return {
        provider: "plaid",
        mode: "live",
        linkToken: response.link_token,
        expiration: response.expiration,
        redirectUri: env.PLAID_REDIRECT_URI
      };
    } catch (error) {
      if (!("redirect_uri" in body) || !shouldRetryLinkTokenWithoutRedirect(error)) {
        throw error;
      }

      const fallbackResponse = await this.request<{
        link_token: string;
        expiration: string;
      }>("/link/token/create", buildLinkTokenCreateBodyWithoutRedirect(input));

      return {
        provider: "plaid",
        mode: "live",
        linkToken: fallbackResponse.link_token,
        expiration: fallbackResponse.expiration,
        redirectUri: undefined
      };
    }
  }

  async exchangePublicToken(input: PublicTokenExchangeRequest): Promise<PlaidTokenExchangeResult> {
    const exchangeResponse = await this.request<{
      access_token: string;
      item_id: string;
    }>("/item/public_token/exchange", {
      public_token: input.publicToken
    });

    const item = await this.getItemStatus(exchangeResponse.access_token);
    const linkedAt = new Date().toISOString();

    return {
      provider: "plaid",
      mode: "live",
      accessToken: exchangeResponse.access_token,
      itemId: exchangeResponse.item_id,
      institutionId: item.item.institution_id ?? "unknown_until_item_lookup",
      institutionName: item.item.institution_name ?? undefined,
      linkedAt
    };
  }

  async getConnectedInstitution(item: PlaidLinkedItem): Promise<ConnectedInstitution> {
    const projectedAt = new Date();
    const [balances, itemStatus, liabilities] = await Promise.all([
      this.getBalances(item.accessToken),
      this.getItemStatus(item.accessToken).catch(() => undefined),
      this.getLiabilities(item.accessToken).catch(() => [])
    ]);

    return toConnectedInstitution({
      itemId: item.itemId,
      institutionId: item.institutionId,
      institutionName: item.institutionName,
      linkedAt: item.linkedAt,
      balances,
      liabilities,
      itemStatus,
      projectedAt
    });
  }

  private async getBalances(accessToken: string): Promise<PlaidAccountBalance[]> {
    const response = await this.request<{
      accounts: PlaidAccountBalance[];
    }>("/accounts/balance/get", {
      access_token: accessToken
    });

    return response.accounts;
  }

  private async getLiabilities(accessToken: string): Promise<PlaidCreditLiability[]> {
    const response = await this.request<{
      liabilities?: {
        credit?: PlaidCreditLiability[];
        mortgage?: PlaidCreditLiability[];
        student?: PlaidCreditLiability[];
      };
    }>("/liabilities/get", {
      access_token: accessToken
    });

    return response.liabilities?.credit ?? [];
  }

  private async getItemStatus(accessToken: string): Promise<PlaidItemStatus> {
    return this.request<PlaidItemStatus>("/item/get", {
      access_token: accessToken
    });
  }

  private async request<T>(path: string, body: Record<string, unknown>): Promise<T> {
    const response = await fetch(`${this.baseURL}${path}`, {
      method: "POST",
      headers: {
        "Content-Type": "application/json",
        "PLAID-CLIENT-ID": env.PLAID_CLIENT_ID!,
        "PLAID-SECRET": env.PLAID_SECRET!
      },
      body: JSON.stringify(body)
    });

    if (!response.ok) {
      const errorBody = await response.text();
      throw new PlaidRequestError(response.status, errorBody);
    }

    return response.json() as Promise<T>;
  }
}

class PlaidRequestError extends Error {
  constructor(
    readonly statusCode: number,
    readonly body: string
  ) {
    super(`Plaid request failed (${statusCode}): ${body}`);
    this.name = "PlaidRequestError";
  }
}

export function createPlaidGateway(): PlaidGateway {
  return hasPlaidCredentials ? new HttpPlaidGateway() : new MockPlaidGateway();
}
