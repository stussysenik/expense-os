import { httpRouter } from "convex/server";
import { httpAction } from "./_generated/server.js";
import { internal } from "./_generated/api.js";
import * as plaid from "./lib/plaidClient.js";
import { parseJwtHeader, verifyPlaidWebhook } from "./lib/plaidWebhook.js";

/**
 * Plaid webhook endpoint (build-secure-finance-hub tasks 5.2 + 7.1). Replaces the
 * Fastify stub that merely echoed the webhook type.
 *
 * Security (7.1): in production (Plaid creds configured) the request is rejected
 * unless its `Plaid-Verification` ES256 JWT verifies against Plaid's published key
 * AND the body's SHA-256 matches the JWT claim. In mock/dev (no creds) verification
 * is skipped — the key can't be fetched and the handler only ever re-fetches data
 * for already-linked items (it trusts no client-supplied data).
 *
 * On a TRANSACTIONS update we schedule an incremental `/transactions/sync` for the
 * affected item. Set `PLAID_WEBHOOK_URL` to `<CONVEX_SITE_URL>/plaid/webhook`.
 */
const plaidWebhook = httpAction(async (ctx, request) => {
  // Read the raw body once — both signature verification and parsing need it.
  const rawBody = await request.text();

  if (plaid.hasPlaidCredentials()) {
    const jwt = request.headers.get("plaid-verification");
    const header = jwt ? parseJwtHeader(jwt) : null;
    if (!jwt || !header?.kid) {
      return new Response("missing or malformed signature", { status: 401 });
    }
    try {
      const jwk = await plaid.webhookVerificationKey(header.kid);
      const verified = await verifyPlaidWebhook(jwt, rawBody, jwk, Date.now());
      if (!verified) return new Response("invalid signature", { status: 401 });
    } catch {
      return new Response("signature verification failed", { status: 401 });
    }
  }

  let body: { webhook_type?: string; webhook_code?: string; item_id?: string };
  try {
    body = JSON.parse(rawBody);
  } catch {
    return new Response("invalid json", { status: 400 });
  }

  const isTransactionsUpdate =
    body.webhook_type === "TRANSACTIONS" &&
    (body.webhook_code === "SYNC_UPDATES_AVAILABLE" ||
      body.webhook_code === "DEFAULT_UPDATE" ||
      body.webhook_code === "INITIAL_UPDATE" ||
      body.webhook_code === "HISTORICAL_UPDATE");

  if (isTransactionsUpdate && body.item_id) {
    await ctx.scheduler.runAfter(0, internal.plaid.syncItemByWebhook, {
      itemId: body.item_id
    });
  }

  return new Response(JSON.stringify({ ok: true }), {
    status: 200,
    headers: { "content-type": "application/json" }
  });
});

const http = httpRouter();
http.route({ path: "/plaid/webhook", method: "POST", handler: plaidWebhook });

export default http;
