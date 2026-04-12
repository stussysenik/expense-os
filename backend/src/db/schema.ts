import { pgTable, text, timestamp, varchar, boolean, jsonb } from "drizzle-orm/pg-core";

// Users table
export const users = pgTable("users", {
  id: varchar("id", { length: 255 }).primaryKey(),
  plaidItemId: varchar("plaid_item_id", { length: 255 }),
  createdAt: timestamp("created_at").defaultNow().notNull(),
  updatedAt: timestamp("updated_at").defaultNow().notNull(),
});

// Plaid linked items — stores access tokens for bank connections
export const plaidItems = pgTable("plaid_items", {
  id: varchar("id", { length: 255 }).primaryKey(), // UUID
  userId: varchar("user_id", { length: 255 }).notNull().references(() => users.id),
  accessToken: text("access_token").notNull(), // Plaid access token (sensitive)
  itemId: varchar("item_id", { length: 255 }).notNull().unique(),
  institutionId: varchar("institution_id", { length: 255 }).notNull(),
  institutionName: varchar("institution_name", { length: 255 }),
  linkedAt: timestamp("linked_at").defaultNow().notNull(),
  createdAt: timestamp("created_at").defaultNow().notNull(),
  updatedAt: timestamp("updated_at").defaultNow().notNull(),
});

// Accounts — individual bank accounts under a Plaid item
export const accounts = pgTable("accounts", {
  id: varchar("id", { length: 255 }).primaryKey(), // Plaid account_id
  plaidItemId: varchar("plaid_item_id", { length: 255 }).notNull().references(() => plaidItems.id),
  userId: varchar("user_id", { length: 255 }).notNull().references(() => users.id),
  displayName: varchar("display_name", { length: 255 }).notNull(),
  kind: varchar("kind", { length: 50 }).notNull(), // AccountKind union
  currencyCode: varchar("currency_code", { length: 3 }).notNull().default("USD"),
  currentBalance: text("current_balance"), // stored as string to preserve precision
  availableBalance: text("available_balance"),
  creditLimit: text("credit_limit"),
  statementBalance: text("statement_balance"),
  minimumDue: text("minimum_due"),
  dueDate: varchar("due_date", { length: 20 }),
  overdue: boolean("overdue").default(false).notNull(),
  rawMetadata: jsonb("raw_metadata"), // store raw Plaid account data
  lastSyncedAt: timestamp("last_synced_at"),
  createdAt: timestamp("created_at").defaultNow().notNull(),
  updatedAt: timestamp("updated_at").defaultNow().notNull(),
});

// Transactions
export const transactions = pgTable("transactions", {
  id: varchar("id", { length: 255 }).primaryKey(), // Plaid transaction_id
  accountId: varchar("account_id", { length: 255 }).notNull().references(() => accounts.id),
  userId: varchar("user_id", { length: 255 }).notNull().references(() => users.id),
  amount: text("amount").notNull(), // stored as string for precision
  currencyCode: varchar("currency_code", { length: 3 }).notNull().default("USD"),
  description: text("description").notNull(),
  merchantName: varchar("merchant_name", { length: 255 }),
  categoryId: varchar("category_id", { length: 255 }),
  categoryLabel: varchar("category_label", { length: 255 }),
  transactionDate: varchar("transaction_date", { length: 20 }).notNull(), // YYYY-MM-DD
  pending: boolean("pending").default(false).notNull(),
  rawMetadata: jsonb("raw_metadata"), // store raw Plaid transaction data
  createdAt: timestamp("created_at").defaultNow().notNull(),
});
