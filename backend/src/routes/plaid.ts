import type { FastifyInstance } from "fastify";
import { z } from "zod";
import {
	createPlaidGateway,
	type PlaidGateway,
	classifyWebhookEvent,
	type PlaidWebhookEvent,
} from "../services/plaid/plaidClient.js";
import type { PlaidItemStore } from "../store/plaidItemStore.js";
import type { TransactionStore } from "../store/transactionStore.js";
import { db, schema } from "../db/index.js";
import { eq } from "drizzle-orm";

const linkTokenSchema = z.object({
	userId: z.string().min(1),
});

const exchangeSchema = z.object({
	userId: z.string().min(1),
	publicToken: z.string().min(1),
});

const userIdSchema = z.object({
	userId: z.string().min(1),
});

const itemIdSchema = z.object({
	userId: z.string().min(1),
	itemId: z.string().min(1),
});

const dateRangeSchema = z.object({
	userId: z.string().min(1),
	startDate: z.string().regex(/^\d{4}-\d{2}-\d{2}$/),
	endDate: z.string().regex(/^\d{4}-\d{2}-\d{2}$/),
});

const removeItemSchema = z.object({
	userId: z.string().min(1),
	itemId: z.string().min(1),
});

interface PlaidRouteDependencies {
	plaidGateway?: PlaidGateway;
	plaidItemStore: PlaidItemStore;
	transactionStore?: TransactionStore | null;
}

export async function registerPlaidRoutes(
	app: FastifyInstance,
	dependencies: PlaidRouteDependencies,
): Promise<void> {
	const plaidGateway = dependencies.plaidGateway ?? createPlaidGateway();
	const { plaidItemStore, transactionStore } = dependencies;

	app.post("/v1/plaid/link-token", async (request) => {
		const body = linkTokenSchema.parse(request.body);
		return plaidGateway.createLinkToken(body);
	});

	app.post("/v1/plaid/update-mode/link-token", async (request) => {
		const body = itemIdSchema.parse(request.body);
		const items = await plaidItemStore.getLinkedItems(body.userId);
		const item = items.find((i) => i.itemId === body.itemId);
		if (!item) {
			return { error: "Item not found", itemId: body.itemId };
		}
		return plaidGateway.createUpdateModeLinkToken(item, body.userId);
	});

	app.post("/v1/plaid/public-token/exchange", async (request) => {
		const body = exchangeSchema.parse(request.body);
		const exchange = await plaidGateway.exchangePublicToken(body);

		const linkedAt = exchange.linkedAt ?? new Date().toISOString();
		const linkedItem = {
			userId: body.userId,
			accessToken: exchange.accessToken,
			itemId: exchange.itemId,
			institutionId: exchange.institutionId,
			institutionName: exchange.institutionName,
			linkedAt,
		};

		if (process.env.DATABASE_URL) {
			await db
				.insert(schema.users)
				.values({
					id: body.userId,
					plaidItemId: exchange.itemId,
				})
				.onConflictDoUpdate({
					target: schema.users.id,
					set: { updatedAt: new Date() },
				});
		}

		await plaidItemStore.saveLinkedItem(linkedItem);

		if (transactionStore) {
			try {
				const thirtyDaysAgo = new Date(
					Date.now() - 30 * 24 * 60 * 60 * 1000,
				)
					.toISOString()
					.slice(0, 10);
				const today = new Date().toISOString().slice(0, 10);

				const [institution, transactions] = await Promise.all([
					plaidGateway.getConnectedInstitution(linkedItem),
					plaidGateway.getTransactions(
						linkedItem,
						thirtyDaysAgo,
						today,
					),
				]);

				const accounts = institution.accounts.map((account) => ({
					id: account.id,
					plaidItemId: exchange.itemId,
					displayName: account.displayName,
					kind: account.kind,
					currencyCode: account.currencyCode,
					currentBalance:
						account.currentBalance != null
							? String(account.currentBalance)
							: undefined,
					creditLimit:
						account.creditLimit != null
							? String(account.creditLimit)
							: undefined,
					statementBalance:
						account.statementBalance != null
							? String(account.statementBalance)
							: undefined,
					minimumDue:
						account.minimumDue != null
							? String(account.minimumDue)
							: undefined,
					dueDate: account.dueDate,
					overdue: account.overdue,
				}));

				await Promise.all([
					transactionStore.saveAccounts(body.userId, accounts),
					transactionStore.saveTransactions(
						body.userId,
						transactions,
					),
				]);

				app.log.info(
					{
						userId: body.userId,
						itemId: exchange.itemId,
						accountCount: accounts.length,
						transactionCount: transactions.length,
					},
					"Persisted initial Plaid data",
				);
			} catch (error) {
				app.log.warn(
					{
						error:
							error instanceof Error
								? error.message
								: String(error),
					},
					"Failed to persist initial Plaid data — data will still be available via live fetch",
				);
			}
		}

		return {
			provider: exchange.provider,
			mode: exchange.mode,
			itemId: exchange.itemId,
			institutionId: exchange.institutionId,
			institutionName: exchange.institutionName,
			linkedAt,
		};
	});

	app.get("/v1/plaid/items", async (request) => {
		const query = userIdSchema.parse(request.query);
		const items = await plaidItemStore.getLinkedItems(query.userId);
		return items.map((item) => ({
			itemId: item.itemId,
			institutionId: item.institutionId,
			institutionName: item.institutionName,
			linkedAt: item.linkedAt,
		}));
	});

	app.get("/v1/plaid/accounts", async (request) => {
		const query = userIdSchema.parse(request.query);
		const items = await plaidItemStore.getLinkedItems(query.userId);
		if (items.length === 0) return [];

		const allAccounts = await Promise.all(
			items.map(async (item) => {
				try {
					const institution =
						await plaidGateway.getConnectedInstitution(item);
					return institution.accounts.map((a) => ({
						...a,
						itemId: item.itemId,
						institutionName: item.institutionName,
					}));
				} catch {
					return [];
				}
			}),
		);

		return allAccounts.flat();
	});

	app.get("/v1/plaid/transactions", async (request) => {
		const query = dateRangeSchema.parse(request.query);
		const items = await plaidItemStore.getLinkedItems(query.userId);
		if (items.length === 0) {
			return transactionStore
				? transactionStore.getTransactions(
						query.userId,
						query.startDate,
						query.endDate,
					)
				: [];
		}

		const allTransactions = await Promise.all(
			items.map((item) =>
				plaidGateway
					.getTransactions(item, query.startDate, query.endDate)
					.catch(() => [] as const),
			),
		);

		return allTransactions.flat();
	});

	app.post("/v1/plaid/item/remove", async (request) => {
		const body = removeItemSchema.parse(request.body);
		const items = await plaidItemStore.getLinkedItems(body.userId);
		const item = items.find((i) => i.itemId === body.itemId);
		if (!item) {
			return { removed: false, error: "Item not found" };
		}

		await plaidGateway.removeItem(item.accessToken);
		if (process.env.DATABASE_URL) {
			await db
				.delete(schema.plaidItems)
				.where(eq(schema.plaidItems.itemId, body.itemId));
		}

		return { removed: true, itemId: body.itemId };
	});

	app.post("/v1/plaid/sync", async (request) => {
		const body = userIdSchema.parse(request.body);
		const items = await plaidItemStore.getLinkedItems(body.userId);
		if (items.length === 0 || !transactionStore) {
			return { synced: false, reason: "no_items_or_store" };
		}

		const thirtyDaysAgo = new Date(Date.now() - 30 * 24 * 60 * 60 * 1000)
			.toISOString()
			.slice(0, 10);
		const today = new Date().toISOString().slice(0, 10);

		let totalTxns = 0;
		let totalAccounts = 0;

		for (const item of items) {
			try {
				const [institution, txns] = await Promise.all([
					plaidGateway.getConnectedInstitution(item),
					plaidGateway.getTransactions(
						item,
						thirtyDaysAgo,
						today,
					),
				]);

				const accounts = institution.accounts.map((a) => ({
					id: a.id,
					plaidItemId: item.itemId,
					displayName: a.displayName,
					kind: a.kind,
					currencyCode: a.currencyCode,
					currentBalance:
						a.currentBalance != null
							? String(a.currentBalance)
							: undefined,
					creditLimit:
						a.creditLimit != null
							? String(a.creditLimit)
							: undefined,
					statementBalance:
						a.statementBalance != null
							? String(a.statementBalance)
							: undefined,
					minimumDue:
						a.minimumDue != null
							? String(a.minimumDue)
							: undefined,
					dueDate: a.dueDate,
					overdue: a.overdue,
				}));

				await Promise.all([
					transactionStore.saveAccounts(body.userId, accounts),
					transactionStore.saveTransactions(body.userId, txns),
				]);

				totalAccounts += accounts.length;
				totalTxns += txns.length;
			} catch (error) {
				app.log.warn(
					{
						itemId: item.itemId,
						error:
							error instanceof Error
								? error.message
								: String(error),
					},
					"Failed to sync item",
				);
			}
		}

		return {
			synced: true,
			itemCount: items.length,
			accountCount: totalAccounts,
			transactionCount: totalTxns,
		};
	});

	app.post("/v1/plaid/webhook", async (request) => {
		const body = request.body as PlaidWebhookEvent | null;
		if (!body || typeof body !== "object" || !("webhook_type" in body)) {
			return { ok: false, error: "invalid_webhook" };
		}

		const classification = classifyWebhookEvent(body);
		app.log.info(
			{
				webhook_type: body.webhook_type,
				webhook_code: body.webhook_code,
				item_id: body.item_id,
				action: classification.action,
			},
			"Plaid webhook received",
		);

		if (classification.action === "reauth_required") {
			app.log.warn(
				{ itemId: classification.itemId, errorCode: classification.errorCode },
				"Item requires re-authentication",
			);
		}

		if (classification.action === "sync_transactions" && transactionStore) {
			// Fire-and-forget: sync in background so webhook responds fast.
			setImmediate(async () => {
				try {
					const allItems = await plaidItemStore.getLinkedItems(
						classification.itemId,
					);
					const item = allItems.find(
						(i) => i.itemId === classification.itemId,
					);
					if (!item) return;

					const thirtyDaysAgo = new Date(
						Date.now() - 30 * 24 * 60 * 60 * 1000,
					)
						.toISOString()
						.slice(0, 10);
					const today = new Date().toISOString().slice(0, 10);

					const [institution, txns] = await Promise.all([
						plaidGateway.getConnectedInstitution(item),
						plaidGateway.getTransactions(item, thirtyDaysAgo, today),
					]);

					const accounts = institution.accounts.map((a) => ({
						id: a.id,
						plaidItemId: item.itemId,
						displayName: a.displayName,
						kind: a.kind,
						currencyCode: a.currencyCode,
						currentBalance:
							a.currentBalance != null
								? String(a.currentBalance)
								: undefined,
						creditLimit:
							a.creditLimit != null
								? String(a.creditLimit)
								: undefined,
						statementBalance:
							a.statementBalance != null
								? String(a.statementBalance)
								: undefined,
						minimumDue:
							a.minimumDue != null ? String(a.minimumDue) : undefined,
						dueDate: a.dueDate,
						overdue: a.overdue,
					}));

					await Promise.all([
						transactionStore.saveAccounts(item.userId, accounts),
						transactionStore.saveTransactions(item.userId, txns),
					]);

					app.log.info(
						{
							itemId: classification.itemId,
							accounts: accounts.length,
							transactions: txns.length,
						},
						"Webhook sync completed",
					);
				} catch (err) {
					app.log.error(
						{ itemId: classification.itemId, err },
						"Webhook sync failed",
					);
				}
			});
		}

		return {
			ok: true,
			receivedAt: new Date().toISOString(),
			action: classification.action,
			itemId: classification.itemId,
		};
	});
}
