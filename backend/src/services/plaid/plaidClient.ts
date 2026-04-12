import { env, hasPlaidCredentials } from "../../config/env.js";
import type {
  ConnectedInstitution,
  LinkTokenRequest,
  LinkTokenResponse,
  PlaidLinkedItem,
  PublicTokenExchangeRequest,
  PublicTokenExchangeResponse,
  Transaction
} from "../../domain/types.js";
import type {
  PlaidAccountBalance,
  PlaidCreditLiability,
  PlaidItemStatus
} from "./plaidProjection.js";
import { toConnectedInstitution } from "./plaidProjection.js";

export interface PlaidGateway {
  createLinkToken(input: LinkTokenRequest): Promise<LinkTokenResponse>;
  createUpdateModeLinkToken(item: PlaidLinkedItem, userId: string): Promise<LinkTokenResponse>;
  exchangePublicToken(input: PublicTokenExchangeRequest): Promise<PlaidTokenExchangeResult>;
  getConnectedInstitution(item: PlaidLinkedItem): Promise<ConnectedInstitution>;
  getTransactions(item: PlaidLinkedItem, startDate: string, endDate: string): Promise<Transaction[]>;
  getAccounts(accessToken: string): Promise<PlaidAccountBalance[]>;
  removeItem(accessToken: string): Promise<{ requestId: string }>;
  getItem(accessToken: string): Promise<PlaidItemStatus>;
}

export interface PlaidTokenExchangeResult extends PublicTokenExchangeResponse {
  accessToken: string;
}

export interface PlaidWebhookEvent {
  webhook_type: string;
  webhook_code: string;
  item_id: string;
  error?: { error_code: string; error_type: string; error_message: string };
  new_transactions?: number;
}

const plaidBaseURLs = {
  sandbox: "https://sandbox.plaid.com",
  development: "https://production.plaid.com",
  production: "https://production.plaid.com"
} as const;

export function buildLinkTokenCreateBody(input: LinkTokenRequest): Record<string, unknown> {
  const body: Record<string, unknown> = {
    client_name: "ExpenseOS",
    language: "en",
    country_codes: ["US"],
    products: ["transactions"],
    required_if_supported_products: ["auth", "liabilities"],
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

export function buildUpdateModeLinkTokenBody(item: PlaidLinkedItem, userId: string): Record<string, unknown> {
  const body: Record<string, unknown> = {
    client_name: "ExpenseOS",
    language: "en",
    country_codes: ["US"],
    products: ["transactions"],
    required_if_supported_products: ["auth", "liabilities"],
    user: { client_user_id: userId },
    access_token: item.accessToken,
    update: { account_selection_enabled: true }
  };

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

export function classifyWebhookEvent(event: PlaidWebhookEvent): WebhookClassification {
  const code = event.webhook_code;
  switch (event.webhook_type) {
    case "TRANSACTIONS":
      if (code === "INITIAL_UPDATE" || code === "HISTORICAL_UPDATE" || code === "DEFAULT_UPDATE") return { action: "sync_transactions", itemId: event.item_id };
      if (code === "TRANSACTIONS_REMOVED") return { action: "remove_transactions", itemId: event.item_id };
      break;
    case "ITEM":
      if (code === "ERROR" || code === "LOGIN_REQUIRED") return { action: "reauth_required", itemId: event.item_id, errorCode: event.error?.error_code };
      if (code === "PENDING_DISCONNECT" || code === "PENDING_EXPIRATION") return { action: "consent_refresh", itemId: event.item_id };
      break;
  }
  return { action: "ignore", itemId: event.item_id };
}

export interface WebhookClassification {
  action: "sync_transactions" | "remove_transactions" | "reauth_required" | "consent_refresh" | "ignore";
  itemId: string;
  errorCode?: string;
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

  async createUpdateModeLinkToken(item: PlaidLinkedItem, userId: string): Promise<LinkTokenResponse> {
    return {
      provider: "plaid",
      mode: "mock",
      linkToken: `mock-update-token-${item.itemId}-${userId}`,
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

  async getTransactions(_item: PlaidLinkedItem, _startDate: string, _endDate: string): Promise<Transaction[]> {
    const now = Date.now();
    const DAY = 86_400_000;
    return [
      { id: "mock-txn-1", accountId: "mock-checking", amount: 42.50, currencyCode: "USD", description: "Whole Foods Market", merchantName: "Whole Foods", timestamp: new Date(now - 1 * DAY).toISOString() },
      { id: "mock-txn-2", accountId: "mock-checking", amount: 15.00, currencyCode: "USD", description: "Netflix subscription", merchantName: "Netflix", timestamp: new Date(now - 3 * DAY).toISOString() },
      { id: "mock-txn-3", accountId: "mock-checking", amount: 8.75, currencyCode: "USD", description: "Uber ride", merchantName: "Uber", timestamp: new Date(now - 5 * DAY).toISOString() },
    ];
  }

  async getAccounts(_accessToken: string): Promise<PlaidAccountBalance[]> {
    return [{
      account_id: "mock-acc-1",
      balances: { current: 500, limit: 2000, iso_currency_code: "USD", unofficial_currency_code: null },
      mask: "1234",
      name: "Mock Credit Card",
      official_name: "Mock Visa Signature",
      subtype: "credit card",
      type: "credit"
    }];
  }

  async removeItem(_accessToken: string): Promise<{ requestId: string }> {
    return { requestId: "mock-request-id" };
  }

  async getItem(_accessToken: string): Promise<PlaidItemStatus> {
    return {
      item: { institution_id: "ins_mock", item_id: "mock-item-id", error: null },
      status: { transactions: { last_successful_update: new Date().toISOString() } }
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

  async createUpdateModeLinkToken(item: PlaidLinkedItem, userId: string): Promise<LinkTokenResponse> {
    const body = buildUpdateModeLinkTokenBody(item, userId);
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

  async getTransactions(item: PlaidLinkedItem, startDate: string, endDate: string): Promise<Transaction[]> {
    const allTransactions: Transaction[] = [];
    let cursor: string | undefined;

    do {
      const response = await this.request<{
        transactions: Array<{
          transaction_id: string;
          account_id: string;
          amount: number;
          iso_currency_code: string | null;
          name: string;
          merchant_name: string | null;
          date: string;
          pending: boolean;
          category: string[] | null;
          category_id: string | null;
        }>;
        next_cursor: string;
        has_more: boolean;
      }>("/transactions/sync", {
        access_token: item.accessToken,
        cursor: cursor ?? "",
        start_date: startDate,
        end_date: endDate,
        count: 500,
        options: { include_original_description: true }
      });

      for (const t of response.transactions) {
        allTransactions.push({
          id: t.transaction_id,
          accountId: t.account_id,
          amount: Math.abs(t.amount),
          currencyCode: t.iso_currency_code ?? "USD",
          description: t.name,
          merchantName: t.merchant_name ?? undefined,
          categoryId: t.category_id ?? undefined,
          categoryLabel: t.category?.[0] ?? undefined,
          timestamp: new Date(t.date).toISOString()
        });
      }

      cursor = response.has_more ? response.next_cursor : undefined;
    } while (cursor);

    if (allTransactions.length > 0) return allTransactions;

    const fallbackResponse = await this.request<{
      transactions: Array<{
        transaction_id: string;
        account_id: string;
        amount: number;
        iso_currency_code: string | null;
        name: string;
        merchant_name: string | null;
        date: string;
        category: string[] | null;
        category_id: string | null;
      }>;
    }>("/transactions/get", {
      access_token: item.accessToken,
      start_date: startDate,
      end_date: endDate,
      options: { count: 500, offset: 0 }
    });

    return fallbackResponse.transactions.map((t) => ({
      id: t.transaction_id,
      accountId: t.account_id,
      amount: Math.abs(t.amount),
      currencyCode: t.iso_currency_code ?? "USD",
      description: t.name,
      merchantName: t.merchant_name ?? undefined,
      categoryId: t.category_id ?? undefined,
      categoryLabel: t.category?.[0] ?? undefined,
      timestamp: new Date(t.date).toISOString()
    }));
  }

  async getAccounts(accessToken: string): Promise<PlaidAccountBalance[]> {
    const response = await this.request<{
      accounts: PlaidAccountBalance[];
    }>("/accounts/balance/get", {
      access_token: accessToken
    });

    return response.accounts;
  }

  async removeItem(accessToken: string): Promise<{ requestId: string }> {
    const response = await this.request<{
      request_id: string;
    }>("/item/remove", {
      access_token: accessToken
    });

    return { requestId: response.request_id };
  }

  async getItem(accessToken: string): Promise<PlaidItemStatus> {
    return this.getItemStatus(accessToken);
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

export class PlaidRequestError extends Error {
  constructor(
    readonly statusCode: number,
    readonly body: string
  ) {
    super(`Plaid request failed (${statusCode}): ${body}`);
    this.name = "PlaidRequestError";
  }

  get errorCode(): string | undefined {
    try {
      return JSON.parse(this.body)?.error_code;
    } catch {
      return undefined;
    }
  }
}

export function createPlaidGateway(): PlaidGateway {
  return hasPlaidCredentials ? new HttpPlaidGateway() : new MockPlaidGateway();
}
