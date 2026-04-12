import type { FastifyInstance } from "fastify";
import { z } from "zod";
import type { KernelClient } from "../services/kernel/client.js";
import type { PlaidGateway } from "../services/plaid/plaidClient.js";
import type { PlaidItemStore } from "../store/plaidItemStore.js";
import type { TransactionStore } from "../store/transactionStore.js";
import { mockSpendDataByUser } from "../domain/spendMockData.js";
import { toSpendSnapshot } from "../domain/spendSnapshot.js";
import type { ConnectedInstitution, Transaction } from "../domain/types.js";

const paramsSchema = z.object({
        userId: z.string().min(1),
});

export interface SpendRouteDependencies {
        kernelClient: KernelClient;
        plaidItemStore: PlaidItemStore;
        plaidGateway: PlaidGateway;
        transactionStore?: TransactionStore | null;
}

export async function registerSpendRoutes(
        app: FastifyInstance,
        dependencies: SpendRouteDependencies,
): Promise<void> {
        const { kernelClient, plaidItemStore, plaidGateway, transactionStore } =
                dependencies;

        app.get("/v1/users/:userId/spend-snapshot", async (request, reply) => {
                const { userId } = paramsSchema.parse(request.params);

                const now = new Date();
                const periodEnd = now.toISOString();
                const periodStart = new Date(
                        now.getTime() - 30 * 24 * 60 * 60 * 1000,
                ).toISOString();
                const startDate = periodStart.slice(0, 10);
                const endDate = periodEnd.slice(0, 10);

                let institutions: ConnectedInstitution[];
                let transactions: Transaction[];

                // Use live Plaid data when items are linked, otherwise fall back to mock
                const linkedItems = await plaidItemStore.getLinkedItems(userId);
                if (linkedItems.length > 0) {
                        // Fetch live data from Plaid, falling back to DB cache on failure
                        const results = await Promise.all(
                                linkedItems.map(async (item) => {
                                        try {
                                                const [inst, txns] =
                                                        await Promise.all([
                                                                plaidGateway.getConnectedInstitution(
                                                                        item,
                                                                ),
                                                                plaidGateway.getTransactions(
                                                                        item,
                                                                        startDate,
                                                                        endDate,
                                                                ),
                                                        ]);

                                                // Persist to DB in the background (don't block the response)
                                                if (transactionStore) {
                                                        Promise.all([
                                                                transactionStore.saveTransactions(
                                                                        userId,
                                                                        txns,
                                                                ),
                                                                transactionStore.saveAccounts(
                                                                        userId,
                                                                        inst.accounts.map(
                                                                                (
                                                                                        a,
                                                                                ) => ({
                                                                                        id: a.id,
                                                                                        plaidItemId:
                                                                                                item.itemId,
                                                                                        displayName:
                                                                                                a.displayName,
                                                                                        kind: a.kind,
                                                                                        currencyCode:
                                                                                                a.currencyCode,
                                                                                        currentBalance:
                                                                                                a.currentBalance !=
                                                                                                null
                                                                                                        ? String(
                                                                                                                  a.currentBalance,
                                                                                                          )
                                                                                                        : undefined,
                                                                                        creditLimit:
                                                                                                a.creditLimit !=
                                                                                                null
                                                                                                        ? String(
                                                                                                                  a.creditLimit,
                                                                                                          )
                                                                                                        : undefined,
                                                                                        statementBalance:
                                                                                                a.statementBalance !=
                                                                                                null
                                                                                                        ? String(
                                                                                                                  a.statementBalance,
                                                                                                          )
                                                                                                        : undefined,
                                                                                        minimumDue:
                                                                                                a.minimumDue !=
                                                                                                null
                                                                                                        ? String(
                                                                                                                  a.minimumDue,
                                                                                                          )
                                                                                                        : undefined,
                                                                                        dueDate: a.dueDate,
                                                                                        overdue: a.overdue,
                                                                                }),
                                                                        ),
                                                                ),
                                                        ]).catch((err) => {
                                                                app.log.warn(
                                                                        {
                                                                                error:
                                                                                        err instanceof
                                                                                        Error
                                                                                                ? err.message
                                                                                                : String(
                                                                                                          err,
                                                                                                  ),
                                                                        },
                                                                        "Failed to persist Plaid data to DB",
                                                                );
                                                        });
                                                }

                                                return { inst, txns };
                                        } catch (error) {
                                                // Live Plaid call failed — try loading from DB cache
                                                if (transactionStore) {
                                                        app.log.info(
                                                                {
                                                                        itemId: item.itemId,
                                                                        error:
                                                                                error instanceof
                                                                                Error
                                                                                        ? error.message
                                                                                        : String(
                                                                                                  error,
                                                                                          ),
                                                                },
                                                                "Live Plaid fetch failed, falling back to DB cache",
                                                        );
                                                        const cachedTxns =
                                                                await transactionStore.getTransactions(
                                                                        userId,
                                                                        startDate,
                                                                        endDate,
                                                                );
                                                        return {
                                                                inst: null,
                                                                txns: cachedTxns,
                                                        };
                                                }
                                                throw error;
                                        }
                                }),
                        );

                        institutions = results
                                .map((r) => r.inst)
                                .filter(
                                        (inst): inst is ConnectedInstitution =>
                                                inst !== null,
                                );

                        transactions = results.flatMap((r) => r.txns);
                } else if (transactionStore) {
                        // No linked items yet — check if we have cached transactions from a previous link
                        const cachedTxns =
                                await transactionStore.getTransactions(
                                        userId,
                                        startDate,
                                        endDate,
                                );
                        if (cachedTxns.length > 0) {
                                institutions = [];
                                transactions = cachedTxns;
                        } else {
                                // Fall back to mock data
                                const mockData = mockSpendDataByUser[userId];
                                if (!mockData) {
                                        return reply
                                                .status(404)
                                                .send({
                                                        error: "User not found",
                                                });
                                }
                                institutions = mockData.institutions;
                                transactions = mockData.transactions;
                        }
                } else {
                        const mockData = mockSpendDataByUser[userId];
                        if (!mockData) {
                                return reply
                                        .status(404)
                                        .send({ error: "User not found" });
                        }
                        institutions = mockData.institutions;
                        transactions = mockData.transactions;
                }

                const classifiedTransactions =
                        await kernelClient.classify(transactions);
                const rollupData = await kernelClient.rollup(
                        classifiedTransactions,
                        periodStart,
                        periodEnd,
                );

                return toSpendSnapshot(
                        userId,
                        institutions,
                        classifiedTransactions,
                        rollupData.categoryBreakdown,
                        rollupData,
                        now,
                );
        });
}
