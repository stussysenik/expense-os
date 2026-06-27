/**
 * Plaid HTTP gateway for the Convex V8 runtime. Ported from the Fastify
 * `plaidClient.ts`, which already used plain `fetch` (no Plaid Node SDK) — so it
 * runs in a default Convex action with `PLAID-SECRET` read from `process.env`,
 * no `"use node"` required (design.md D2a).
 *
 * With no credentials configured the gateway returns deterministic mock data, so
 * the connect → exchange → refresh path is exercisable locally and in unit tests
 * without a Plaid account (parity with the Fastify MockPlaidGateway).
 */

import type {
  PlaidAccountBalance,
  PlaidCreditLiability,
  PlaidItemStatus
} from "./plaidProjection.js";

const PLAID_BASE_URLS = {
  sandbox: "https://sandbox.plaid.com",
  development: "https://development.plaid.com",
  production: "https://production.plaid.com"
} as const;

type PlaidEnv = keyof typeof PLAID_BASE_URLS;

export interface LinkTokenResult {
  linkToken: string;
  expiration: string;
  mode: "live" | "mock";
}

export interface ExchangeResult {
  accessToken: string;
  itemId: string;
  institutionId: string;
  institutionName?: string;
}

export interface ItemData {
  balances: PlaidAccountBalance[];
  liabilities: PlaidCreditLiability[];
  itemStatus?: PlaidItemStatus;
}

export interface PlaidTransaction {
  transaction_id: string;
  account_id: string;
  amount: number;
  iso_currency_code: string | null;
  date: string;
  name: string;
  pending: boolean;
  category: string[] | null;
  personal_finance_category?: { primary?: string | null } | null;
}

export interface TransactionsSyncPage {
  added: PlaidTransaction[];
  modified: PlaidTransaction[];
  removed: string[]; // transaction_ids
  nextCursor: string;
  hasMore: boolean;
}

function plaidEnv(): PlaidEnv {
  const value = process.env.PLAID_ENV;
  return value === "development" || value === "production" ? value : "sandbox";
}

function credentials(): { clientId: string; secret: string } | null {
  const clientId = process.env.PLAID_CLIENT_ID;
  const secret = process.env.PLAID_SECRET;
  return clientId && secret ? { clientId, secret } : null;
}

/** True when live Plaid credentials are configured; otherwise the gateway mocks. */
export function hasPlaidCredentials(): boolean {
  return credentials() !== null;
}

/** The Plaid environment the gateway targets (sandbox unless `PLAID_ENV` overrides). */
export function plaidEnvironment(): PlaidEnv {
  return plaidEnv();
}

async function plaidPost<T>(path: string, body: Record<string, unknown>): Promise<T> {
  const creds = credentials();
  if (!creds) {
    throw new Error("Plaid credentials are not configured");
  }

  const response = await fetch(`${PLAID_BASE_URLS[plaidEnv()]}${path}`, {
    method: "POST",
    headers: {
      "Content-Type": "application/json",
      "PLAID-CLIENT-ID": creds.clientId,
      "PLAID-SECRET": creds.secret
    },
    body: JSON.stringify(body)
  });

  if (!response.ok) {
    // Surface the status but never echo our request body (which carries the access token).
    throw new Error(`Plaid request failed (${response.status}) on ${path}`);
  }

  return response.json() as Promise<T>;
}

function linkTokenBody(userId: string): Record<string, unknown> {
  const body: Record<string, unknown> = {
    client_name: "ExpenseOS",
    language: "en",
    country_codes: ["US"],
    products: ["transactions"],
    required_if_supported_products: ["liabilities"],
    user: { client_user_id: userId }
  };
  if (process.env.PLAID_WEBHOOK_URL) body.webhook = process.env.PLAID_WEBHOOK_URL;
  if (process.env.PLAID_REDIRECT_URI) body.redirect_uri = process.env.PLAID_REDIRECT_URI;
  return body;
}

export async function createLinkToken(userId: string): Promise<LinkTokenResult> {
  if (!hasPlaidCredentials()) {
    return {
      linkToken: `mock-link-token-${userId}`,
      expiration: new Date(Date.now() + 30 * 60 * 1000).toISOString(),
      mode: "mock"
    };
  }

  const response = await plaidPost<{ link_token: string; expiration: string }>(
    "/link/token/create",
    linkTokenBody(userId)
  );
  return { linkToken: response.link_token, expiration: response.expiration, mode: "live" };
}

export async function exchangePublicToken(
  userId: string,
  publicToken: string
): Promise<ExchangeResult> {
  if (!hasPlaidCredentials()) {
    return {
      accessToken: `mock-access-token-${userId}`,
      itemId: `mock-item-${userId}`,
      institutionId: "ins_mock_plaid",
      institutionName: "Mock Plaid"
    };
  }

  const exchange = await plaidPost<{ access_token: string; item_id: string }>(
    "/item/public_token/exchange",
    { public_token: publicToken }
  );
  const status = await plaidPost<PlaidItemStatus>("/item/get", {
    access_token: exchange.access_token
  });

  return {
    accessToken: exchange.access_token,
    itemId: exchange.item_id,
    institutionId: status.item.institution_id ?? "unknown_until_item_lookup",
    institutionName: status.item.institution_name ?? undefined
  };
}

export async function fetchItemData(accessToken: string): Promise<ItemData> {
  if (!hasPlaidCredentials()) {
    const due = new Date(Date.now() + 7 * 86_400_000).toISOString().slice(0, 10);
    return {
      balances: [
        {
          account_id: "mock-card",
          balances: { current: 500, limit: 2000, iso_currency_code: "USD", unofficial_currency_code: null },
          name: "Mock linked credit card",
          official_name: null,
          subtype: "credit card",
          type: "credit"
        }
      ],
      liabilities: [
        {
          account_id: "mock-card",
          is_overdue: false,
          last_statement_balance: 450,
          last_statement_issue_date: new Date(Date.now() - 20 * 86_400_000).toISOString().slice(0, 10),
          minimum_payment_amount: 25,
          next_payment_due_date: due
        }
      ]
    };
  }

  const [balances, liabilities, itemStatus] = await Promise.all([
    plaidPost<{ accounts: PlaidAccountBalance[] }>("/accounts/balance/get", {
      access_token: accessToken
    }).then((r) => r.accounts),
    plaidPost<{ liabilities?: { credit?: PlaidCreditLiability[] } }>("/liabilities/get", {
      access_token: accessToken
    })
      .then((r) => r.liabilities?.credit ?? [])
      .catch(() => [] as PlaidCreditLiability[]),
    plaidPost<PlaidItemStatus>("/item/get", { access_token: accessToken }).catch(() => undefined)
  ]);

  return { balances, liabilities, itemStatus };
}

/**
 * One page of `/transactions/sync`. The caller loops while `hasMore` is true,
 * threading `nextCursor`. Mock mode returns a single page (one purchase + one
 * payment on the mock card) on the first call, then nothing once a cursor exists.
 */
export async function transactionsSync(
  accessToken: string,
  cursor?: string
): Promise<TransactionsSyncPage> {
  if (!hasPlaidCredentials()) {
    if (cursor) {
      return { added: [], modified: [], removed: [], nextCursor: cursor, hasMore: false };
    }
    const today = new Date(Date.now()).toISOString().slice(0, 10);
    return {
      added: [
        {
          transaction_id: "mock-txn-purchase",
          account_id: "mock-card",
          amount: 42.5,
          iso_currency_code: "USD",
          date: today,
          name: "Coffee Bar",
          pending: false,
          category: ["Food and Drink", "Coffee Shop"],
          personal_finance_category: { primary: "FOOD_AND_DRINK" }
        },
        {
          transaction_id: "mock-txn-payment",
          account_id: "mock-card",
          amount: -150,
          iso_currency_code: "USD",
          date: today,
          name: "Payment Thank You",
          pending: false,
          category: ["Payment"],
          personal_finance_category: { primary: "LOAN_PAYMENTS" }
        }
      ],
      modified: [],
      removed: [],
      nextCursor: "mock-cursor-done",
      hasMore: false
    };
  }

  const response = await plaidPost<{
    added: PlaidTransaction[];
    modified: PlaidTransaction[];
    removed: { transaction_id: string }[];
    next_cursor: string;
    has_more: boolean;
  }>("/transactions/sync", { access_token: accessToken, cursor, count: 250 });

  return {
    added: response.added,
    modified: response.modified,
    removed: response.removed.map((r) => r.transaction_id),
    nextCursor: response.next_cursor,
    hasMore: response.has_more
  };
}

// ---------------------------------------------------------------------------
// Plaid Layer — phone-number login (instant onboarding).
//
// Layer is a distinct Link flow: `/session/token/create` (not /link/token/create)
// mints a token from a Dashboard-configured template; Link verifies the phone via
// Plaid's own OTP; then `/user_account/session/get` returns the user-permissioned
// identity plus already-linked Items (access tokens included — no exchange step).
// There is intentionally NO mock path: without a real template the call throws a
// clear error rather than fabricating an identity (you can't "log in" to a mock).
// ---------------------------------------------------------------------------

export interface LayerSessionResult {
  linkToken: string;
  expiration: string;
}

export interface LayerIdentity {
  firstName?: string;
  lastName?: string;
  email?: string;
  street?: string;
  street2?: string;
  city?: string;
  region?: string;
  postalCode?: string;
  country?: string;
  dateOfBirth?: string;
}

export interface LayerUserResult {
  phoneNumber: string | null;
  identity: LayerIdentity;
  items: { itemId: string; accessToken: string }[];
}

/** True when a Layer template is configured; gates the phone-login entry point. */
export function hasLayerTemplate(): boolean {
  return Boolean(process.env.PLAID_LAYER_TEMPLATE_ID);
}

/**
 * Mint a Layer session token for `clientUserId` (an opaque id we own — the real
 * user is resolved by phone after Link returns). Throws if Plaid creds or the
 * Layer template aren't configured, so the client surfaces a precise reason.
 */
export async function createLayerSession(clientUserId: string): Promise<LayerSessionResult> {
  if (!hasPlaidCredentials()) {
    throw new Error("Plaid credentials are not configured");
  }
  const templateId = process.env.PLAID_LAYER_TEMPLATE_ID;
  if (!templateId) {
    throw new Error("Plaid Layer is not configured (PLAID_LAYER_TEMPLATE_ID is missing).");
  }

  const body: Record<string, unknown> = {
    template_id: templateId,
    user: { client_user_id: clientUserId }
  };
  if (process.env.PLAID_WEBHOOK_URL) body.webhook_url = process.env.PLAID_WEBHOOK_URL;
  if (process.env.PLAID_REDIRECT_URI) body.redirect_uri = process.env.PLAID_REDIRECT_URI;

  const response = await plaidPost<{ link: { link_token: string; expiration: string } }>(
    "/session/token/create",
    body
  );
  return { linkToken: response.link.link_token, expiration: response.link.expiration };
}

interface UserAccountSessionResponse {
  identity?: {
    name?: { first_name?: string | null; last_name?: string | null } | null;
    address?: {
      street?: string | null;
      street2?: string | null;
      city?: string | null;
      region?: string | null;
      postal_code?: string | null;
      country?: string | null;
    } | null;
    email?: string | null;
    phone_number?: string | null;
    date_of_birth?: string | null;
  } | null;
  items?: { item_id: string; access_token: string }[] | null;
}

const clean = (value?: string | null): string | undefined =>
  value === null || value === undefined || value === "" ? undefined : value;

/**
 * Exchange a Layer `public_token` for the user-permissioned identity + linked
 * Items. Per the Layer API, identity is nested under `identity` and `items[]`
 * already carries each `access_token` (so no `/item/public_token/exchange`).
 */
export async function getUserAccountSession(publicToken: string): Promise<LayerUserResult> {
  if (!hasPlaidCredentials()) {
    throw new Error("Plaid credentials are not configured");
  }

  const response = await plaidPost<UserAccountSessionResponse>("/user_account/session/get", {
    public_token: publicToken
  });

  const identity = response.identity ?? {};
  return {
    phoneNumber: clean(identity.phone_number) ?? null,
    identity: {
      firstName: clean(identity.name?.first_name),
      lastName: clean(identity.name?.last_name),
      email: clean(identity.email),
      street: clean(identity.address?.street),
      street2: clean(identity.address?.street2),
      city: clean(identity.address?.city),
      region: clean(identity.address?.region),
      postalCode: clean(identity.address?.postal_code),
      country: clean(identity.address?.country),
      dateOfBirth: clean(identity.date_of_birth)
    },
    items: (response.items ?? []).map((item) => ({
      itemId: item.item_id,
      accessToken: item.access_token
    }))
  };
}

/**
 * Resolve an Item's institution from just its access token. Layer hands us the
 * access token directly (no public-token exchange), but `saveItem` still needs
 * the institution, so we do the same `/item/get` lookup `exchangePublicToken` does.
 */
export async function itemInstitution(
  accessToken: string
): Promise<{ institutionId: string; institutionName?: string }> {
  if (!hasPlaidCredentials()) {
    throw new Error("Plaid credentials are not configured");
  }
  const status = await plaidPost<PlaidItemStatus>("/item/get", { access_token: accessToken });
  return {
    institutionId: status.item.institution_id ?? "unknown_until_item_lookup",
    institutionName: status.item.institution_name ?? undefined
  };
}

/** Best-effort `/item/remove`; mock mode is a no-op. Caller wipes local rows regardless. */
export async function removeItem(accessToken: string): Promise<void> {
  if (!hasPlaidCredentials()) return;
  await plaidPost("/item/remove", { access_token: accessToken });
}

/** Fetch the public JWK Plaid used to sign a webhook (for signature verification). */
export async function webhookVerificationKey(keyId: string): Promise<{
  kty: string;
  crv: string;
  x: string;
  y: string;
}> {
  const response = await plaidPost<{
    key: { kty: string; crv: string; x: string; y: string };
  }>("/webhook_verification_key/get", { key_id: keyId });
  return response.key;
}
