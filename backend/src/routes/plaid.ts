import type { FastifyInstance } from "fastify";
import { z } from "zod";
import { createPlaidGateway, type PlaidGateway } from "../services/plaid/plaidClient.js";
import type { PlaidItemStore } from "../store/plaidItemStore.js";

const linkTokenSchema = z.object({
  userId: z.string().min(1)
});

const exchangeSchema = z.object({
  userId: z.string().min(1),
  publicToken: z.string().min(1)
});

interface PlaidRouteDependencies {
  plaidGateway?: PlaidGateway;
  plaidItemStore: PlaidItemStore;
}

export async function registerPlaidRoutes(app: FastifyInstance, dependencies: PlaidRouteDependencies): Promise<void> {
  const plaidGateway = dependencies.plaidGateway ?? createPlaidGateway();
  const { plaidItemStore } = dependencies;

  app.post("/v1/plaid/link-token", async (request) => {
    const body = linkTokenSchema.parse(request.body);
    return plaidGateway.createLinkToken(body);
  });

  app.post("/v1/plaid/public-token/exchange", async (request) => {
    const body = exchangeSchema.parse(request.body);
    const exchange = await plaidGateway.exchangePublicToken(body);

    await plaidItemStore.saveLinkedItem({
      userId: body.userId,
      accessToken: exchange.accessToken,
      itemId: exchange.itemId,
      institutionId: exchange.institutionId,
      institutionName: exchange.institutionName,
      linkedAt: exchange.linkedAt ?? new Date().toISOString()
    });

    return {
      provider: exchange.provider,
      mode: exchange.mode,
      itemId: exchange.itemId,
      institutionId: exchange.institutionId,
      institutionName: exchange.institutionName,
      linkedAt: exchange.linkedAt
    };
  });

  app.post("/v1/plaid/webhook", async (request) => ({
    ok: true,
    receivedAt: new Date().toISOString(),
    type: typeof request.body === "object" && request.body !== null && "webhook_type" in request.body
      ? (request.body as Record<string, unknown>).webhook_type
      : "unknown"
  }));
}
