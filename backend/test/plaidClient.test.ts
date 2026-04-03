import { describe, expect, it } from "vitest";
import {
  buildLinkTokenCreateBody,
  shouldRetryLinkTokenWithoutRedirect
} from "../src/services/plaid/plaidClient.js";

describe("buildLinkTokenCreateBody", () => {
  it("requests transactions broadly and liabilities when supported", () => {
    const body = buildLinkTokenCreateBody({ userId: "demo-user" });

    expect(body.products).toEqual(["transactions"]);
    expect(body.required_if_supported_products).toEqual(["liabilities"]);
    expect(body.enable_multi_item_link).toBeUndefined();
    expect(body.user).toEqual({ client_user_id: "demo-user" });
  });

  it("identifies Plaid redirect-uri configuration failures for non-OAuth fallback", () => {
    const error = new Error(`Plaid request failed (400): {
  "error_code": "INVALID_FIELD",
  "error_message": "OAuth redirect URI must be configured in the developer dashboard. See https://plaid.com/docs/#oauth-redirect-uris"
}`);

    expect(shouldRetryLinkTokenWithoutRedirect(error)).toBe(true);
  });

  it("does not retry unrelated Plaid failures without redirect", () => {
    const error = new Error(`Plaid request failed (400): {
  "error_code": "INVALID_BODY",
  "error_message": "Request body malformed"
}`);

    expect(shouldRetryLinkTokenWithoutRedirect(error)).toBe(false);
  });
});
