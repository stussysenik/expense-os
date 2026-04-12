import { eq, and, gte, lte } from "drizzle-orm";
import { db, schema } from "../db/index.js";
import type { Transaction } from "../domain/types.js";

export interface TransactionStore {
  saveTransactions(userId: string, transactions: Transaction[]): Promise<void>;
  getTransactions(userId: string, startDate?: string, endDate?: string): Promise<Transaction[]>;
  saveAccounts(userId: string, accounts: Array<{
    id: string;
    plaidItemId: string;
    displayName: string;
    kind: string;
    currencyCode: string;
    currentBalance?: string;
    availableBalance?: string;
    creditLimit?: string;
    statementBalance?: string;
    minimumDue?: string;
    dueDate?: string;
    overdue?: boolean;
    rawMetadata?: Record<string, unknown>;
  }>): Promise<void>;
  getAccounts(userId: string): Promise<Array<{
    id: string;
    plaidItemId: string;
    displayName: string;
    kind: string;
    currencyCode: string;
    currentBalance?: string;
    rawMetadata?: Record<string, unknown>;
  }>>;
}

export class DbTransactionStore implements TransactionStore {
  async saveTransactions(userId: string, transactions: Transaction[]): Promise<void> {
    if (transactions.length === 0) return;

    const values = transactions.map((t) => ({
      id: t.id,
      accountId: t.accountId,
      userId,
      amount: String(t.amount),
      currencyCode: t.currencyCode,
      description: t.description,
      merchantName: t.merchantName ?? null,
      categoryId: t.categoryId ?? null,
      categoryLabel: t.categoryLabel ?? null,
      transactionDate: t.timestamp.slice(0, 10),
      pending: false,
    }));

    for (const value of values) {
      await db.insert(schema.transactions).values(value).onConflictDoNothing();
    }
  }

  async getTransactions(userId: string, startDate?: string, endDate?: string): Promise<Transaction[]> {
    const conditions = [eq(schema.transactions.userId, userId)];
    if (startDate) conditions.push(gte(schema.transactions.transactionDate, startDate));
    if (endDate) conditions.push(lte(schema.transactions.transactionDate, endDate));

    const rows = await db.select().from(schema.transactions).where(and(...conditions));
    return rows.map((row) => ({
      id: row.id,
      accountId: row.accountId,
      amount: Number(row.amount),
      currencyCode: row.currencyCode,
      description: row.description,
      merchantName: row.merchantName ?? undefined,
      categoryId: row.categoryId ?? undefined,
      categoryLabel: row.categoryLabel ?? undefined,
      timestamp: new Date(row.transactionDate).toISOString(),
    }));
  }

  async saveAccounts(userId: string, accounts: Array<{
    id: string;
    plaidItemId: string;
    displayName: string;
    kind: string;
    currencyCode: string;
    currentBalance?: string;
    availableBalance?: string;
    creditLimit?: string;
    statementBalance?: string;
    minimumDue?: string;
    dueDate?: string;
    overdue?: boolean;
    rawMetadata?: Record<string, unknown>;
  }>): Promise<void> {
    for (const account of accounts) {
      await db.insert(schema.accounts).values({
        id: account.id,
        plaidItemId: account.plaidItemId,
        userId,
        displayName: account.displayName,
        kind: account.kind,
        currencyCode: account.currencyCode,
        currentBalance: account.currentBalance ?? null,
        availableBalance: account.availableBalance ?? null,
        creditLimit: account.creditLimit ?? null,
        statementBalance: account.statementBalance ?? null,
        minimumDue: account.minimumDue ?? null,
        dueDate: account.dueDate ?? null,
        overdue: account.overdue ?? false,
        rawMetadata: account.rawMetadata ?? null,
        lastSyncedAt: new Date(),
      }).onConflictDoUpdate({
        target: schema.accounts.id,
        set: {
          displayName: account.displayName,
          kind: account.kind,
          currencyCode: account.currencyCode,
          currentBalance: account.currentBalance ?? null,
          availableBalance: account.availableBalance ?? null,
          creditLimit: account.creditLimit ?? null,
          statementBalance: account.statementBalance ?? null,
          minimumDue: account.minimumDue ?? null,
          dueDate: account.dueDate ?? null,
          overdue: account.overdue ?? false,
          rawMetadata: account.rawMetadata ?? null,
          lastSyncedAt: new Date(),
          updatedAt: new Date(),
        },
      });
    }
  }

  async getAccounts(userId: string): Promise<Array<{
    id: string;
    plaidItemId: string;
    displayName: string;
    kind: string;
    currencyCode: string;
    currentBalance?: string;
    rawMetadata?: Record<string, unknown>;
  }>> {
    const rows = await db.select().from(schema.accounts).where(eq(schema.accounts.userId, userId));
    return rows.map((row) => ({
      id: row.id,
      plaidItemId: row.plaidItemId,
      displayName: row.displayName,
      kind: row.kind,
      currencyCode: row.currencyCode,
      currentBalance: row.currentBalance ?? undefined,
      rawMetadata: row.rawMetadata as Record<string, unknown> | undefined,
    }));
  }
}

export function createTransactionStore(): TransactionStore | null {
  if (process.env.DATABASE_URL) {
    return new DbTransactionStore();
  }
  return null;
}
