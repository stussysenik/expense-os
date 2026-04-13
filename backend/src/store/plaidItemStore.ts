import { eq } from "drizzle-orm";
import { db, schema } from "../db/index.js";
import type { PlaidLinkedItem } from "../domain/types.js";
import { encryptToken, decryptToken, isEncryptedBlob } from "./tokenCrypto.js";

/** AES-256-GCM key (hex). Set PLAID_TOKEN_ENCRYPTION_KEY in env to enable at-rest encryption. */
const encryptionKey = process.env.PLAID_TOKEN_ENCRYPTION_KEY ?? null;

function maybeEncrypt(token: string): string {
	return encryptionKey ? encryptToken(token, encryptionKey) : token;
}

function maybeDecrypt(stored: string): string {
	if (encryptionKey && isEncryptedBlob(stored)) {
		return decryptToken(stored, encryptionKey);
	}
	return stored; // passthrough when key absent or token already plain
}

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
                                accessToken: maybeEncrypt(item.accessToken),
                                itemId: item.itemId,
                                institutionId: item.institutionId,
                                institutionName: item.institutionName ?? null,
                                linkedAt: new Date(item.linkedAt),
                        })
                        .onConflictDoUpdate({
                                target: schema.plaidItems.itemId,
                                set: {
                                        accessToken: maybeEncrypt(item.accessToken),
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
                        accessToken: maybeDecrypt(row.accessToken),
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
