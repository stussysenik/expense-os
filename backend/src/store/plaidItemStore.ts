import { eq } from "drizzle-orm";
import { db, schema } from "../db/index.js";
import type { PlaidLinkedItem } from "../domain/types.js";

export interface PlaidItemStore {
        saveLinkedItem(item: PlaidLinkedItem): Promise<void>;
        getLinkedItems(userId: string): Promise<PlaidLinkedItem[]>;
}

export class InMemoryPlaidItemStore implements PlaidItemStore {
        private readonly itemsByUser = new Map<
                string,
                Map<string, PlaidLinkedItem>
        >();

        async saveLinkedItem(item: PlaidLinkedItem): Promise<void> {
                const userItems =
                        this.itemsByUser.get(item.userId) ??
                        new Map<string, PlaidLinkedItem>();
                userItems.set(item.itemId, item);
                this.itemsByUser.set(item.userId, userItems);
        }

        async getLinkedItems(userId: string): Promise<PlaidLinkedItem[]> {
                return [...(this.itemsByUser.get(userId)?.values() ?? [])];
        }
}

export class DbPlaidItemStore implements PlaidItemStore {
        async saveLinkedItem(item: PlaidLinkedItem): Promise<void> {
                await db
                        .insert(schema.plaidItems)
                        .values({
                                id: crypto.randomUUID(),
                                userId: item.userId,
                                accessToken: item.accessToken,
                                itemId: item.itemId,
                                institutionId: item.institutionId,
                                institutionName: item.institutionName ?? null,
                                linkedAt: new Date(item.linkedAt),
                        })
                        .onConflictDoUpdate({
                                target: schema.plaidItems.itemId,
                                set: {
                                        accessToken: item.accessToken,
                                        institutionId: item.institutionId,
                                        institutionName:
                                                item.institutionName ?? null,
                                        updatedAt: new Date(),
                                },
                        });
        }

        async getLinkedItems(userId: string): Promise<PlaidLinkedItem[]> {
                const rows = await db
                        .select()
                        .from(schema.plaidItems)
                        .where(eq(schema.plaidItems.userId, userId));
                return rows.map((row) => ({
                        userId: row.userId,
                        accessToken: row.accessToken,
                        itemId: row.itemId,
                        institutionId: row.institutionId,
                        institutionName: row.institutionName ?? undefined,
                        linkedAt: row.linkedAt.toISOString(),
                }));
        }
}

export function createPlaidItemStore(): PlaidItemStore {
        if (process.env.DATABASE_URL) {
                return new DbPlaidItemStore();
        }
        return new InMemoryPlaidItemStore();
}
