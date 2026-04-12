import { describe, expect, it } from "vitest";
import {
  buildLinkTokenCreateBody,
  buildUpdateModeLinkTokenBody,
  shouldRetryLinkTokenWithoutRedirect,
  classifyWebhookEvent,
  PlaidRequestError,
} from "../src/services/plaid/plaidClient.js";
import { env } from "../src/config/env.js";
import type { PlaidLinkedItem } from "../src/domain/types.js";

describe("buildLinkTokenCreateBody", () => {
  it("requests transactions and auth+liabilities when supported", () => {
    const body = buildLinkTokenCreateBody({ userId: "demo-user" });

    expect(body.products).toEqual(["transactions"]);
    expect(body.required_if_supported_products).toEqual(["auth", "liabilities"]);
    expect(body.user).toEqual({ client_user_id: "demo-user" });
    expect(body.client_name).toBe("ExpenseOS");
    expect(body.language).toBe("en");
    expect(body.country_codes).toEqual(["US"]);
  });

  it("includes redirect_uri when env has it configured", () => {
    if (env.PLAID_REDIRECT_URI) {
      const body = buildLinkTokenCreateBody({ userId: "u1" });
      expect(body.redirect_uri).toBe(env.PLAID_REDIRECT_URI);
    }
  });

  it("omits redirect_uri when env does not configure it", () => {
    if (!env.PLAID_REDIRECT_URI) {
      const body = buildLinkTokenCreateBody({ userId: "u1" });
      expect(body.redirect_uri).toBeUndefined();
    }
  });
});

describe("buildUpdateModeLinkTokenBody", () => {
  const item: PlaidLinkedItem = {
    userId: "u1",
    accessToken: "access-sandbox-123",
    itemId: "item-123",
    institutionId: "ins_1",
    institutionName: "Chase",
    linkedAt: "2026-01-01T00:00:00.000Z",
  };

  it("includes access_token and update config for update mode", () => {
    const body = buildUpdateModeLinkTokenBody(item, "u1");

    expect(body.access_token).toBe("access-sandbox-123");
    expect(body.update).toEqual({ account_selection_enabled: true });
    expect(body.user).toEqual({ client_user_id: "u1" });
    expect(body.products).toEqual(["transactions"]);
  });

  it("includes redirect_uri when env has it configured", () => {
    if (env.PLAID_REDIRECT_URI) {
      const body = buildUpdateModeLinkTokenBody(item, "u1");
      expect(body.redirect_uri).toBe(env.PLAID_REDIRECT_URI);
    }
  });
});

describe("shouldRetryLinkTokenWithoutRedirect", () => {
  it("retries on OAuth redirect URI misconfiguration", () => {
    const error = new Error(`Plaid request failed (400): {
  "error_code": "INVALID_FIELD",
  "error_message": "OAuth redirect URI must be configured in the developer dashboard."
}`);
    expect(shouldRetryLinkTokenWithoutRedirect(error)).toBe(true);
  });

  it("does not retry unrelated 400 errors", () => {
    const error = new Error(`Plaid request failed (400): {
  "error_code": "INVALID_BODY",
  "error_message": "Request body malformed"
}`);
    expect(shouldRetryLinkTokenWithoutRedirect(error)).toBe(false);
  });

  it("does not retry non-400 errors", () => {
    const error = new Error("Plaid request failed (500): Internal Server Error");
    expect(shouldRetryLinkTokenWithoutRedirect(error)).toBe(false);
  });
});

describe("classifyWebhookEvent", () => {
  it("classifies INITIAL_UPDATE as sync_transactions", () => {
    const result = classifyWebhookEvent({
      webhook_type: "TRANSACTIONS",
      webhook_code: "INITIAL_UPDATE",
      item_id: "item-1",
    });
    expect(result).toEqual({ action: "sync_transactions", itemId: "item-1" });
  });

  it("classifies HISTORICAL_UPDATE as sync_transactions", () => {
    const result = classifyWebhookEvent({
      webhook_type: "TRANSACTIONS",
      webhook_code: "HISTORICAL_UPDATE",
      item_id: "item-2",
    });
    expect(result).toEqual({ action: "sync_transactions", itemId: "item-2" });
  });

  it("classifies DEFAULT_UPDATE as sync_transactions", () => {
    const result = classifyWebhookEvent({
      webhook_type: "TRANSACTIONS",
      webhook_code: "DEFAULT_UPDATE",
      item_id: "item-3",
    });
    expect(result).toEqual({ action: "sync_transactions", itemId: "item-3" });
  });

  it("classifies TRANSACTIONS_REMOVED", () => {
    const result = classifyWebhookEvent({
      webhook_type: "TRANSACTIONS",
      webhook_code: "TRANSACTIONS_REMOVED",
      item_id: "item-4",
    });
    expect(result).toEqual({ action: "remove_transactions", itemId: "item-4" });
  });

  it("classifies ITEM ERROR as reauth_required", () => {
    const result = classifyWebhookEvent({
      webhook_type: "ITEM",
      webhook_code: "ERROR",
      item_id: "item-5",
      error: { error_code: "ITEM_LOGIN_REQUIRED", error_type: "ITEM_ERROR", error_message: "test" },
    });
    expect(result).toEqual({ action: "reauth_required", itemId: "item-5", errorCode: "ITEM_LOGIN_REQUIRED" });
  });

  it("classifies LOGIN_REQUIRED as reauth_required", () => {
    const result = classifyWebhookEvent({
      webhook_type: "ITEM",
      webhook_code: "LOGIN_REQUIRED",
      item_id: "item-6",
    });
    expect(result).toEqual({ action: "reauth_required", itemId: "item-6" });
  });

  it("classifies PENDING_DISCONNECT as consent_refresh", () => {
    const result = classifyWebhookEvent({
      webhook_type: "ITEM",
      webhook_code: "PENDING_DISCONNECT",
      item_id: "item-7",
    });
    expect(result).toEqual({ action: "consent_refresh", itemId: "item-7" });
  });

  it("classifies PENDING_EXPIRATION as consent_refresh", () => {
    const result = classifyWebhookEvent({
      webhook_type: "ITEM",
      webhook_code: "PENDING_EXPIRATION",
      item_id: "item-8",
    });
    expect(result).toEqual({ action: "consent_refresh", itemId: "item-8" });
  });

  it("ignores unknown webhook types", () => {
    const result = classifyWebhookEvent({
      webhook_type: "UNKNOWN",
      webhook_code: "SOMETHING",
      item_id: "item-9",
    });
    expect(result).toEqual({ action: "ignore", itemId: "item-9" });
  });
});

describe("PlaidRequestError", () => {
  it("extracts error_code from JSON body", () => {
    const error = new PlaidRequestError(400, '{"error_code":"INVALID_CREDENTIALS","error_type":"ITEM_ERROR"}');
    expect(error.errorCode).toBe("INVALID_CREDENTIALS");
  });

  it("returns undefined for non-JSON body", () => {
    const error = new PlaidRequestError(500, "Internal Server Error");
    expect(error.errorCode).toBeUndefined();
  });

  it("preserves statusCode and body", () => {
    const error = new PlaidRequestError(429, '{"error_code":"RATE_LIMIT_EXCEEDED"}');
    expect(error.statusCode).toBe(429);
    expect(error.body).toBe('{"error_code":"RATE_LIMIT_EXCEEDED"}');
  });
});
