import type { Transaction, VelocityTrend, CategoryBreakdown } from "../../domain/types.js";
import { env } from "../../config/env.js";

export interface SpendRollupResponse {
  currencyCode: string;
  totalSpent: number;
  periodStart: string;
  periodEnd: string;
  dailyAverage: number;
  velocityTrend: VelocityTrend;
  categoryBreakdown: CategoryBreakdown[];
  topMerchants: Array<{ name: string; total: number }>;
  transactionCount: number;
}

export interface KernelClient {
  classify(transactions: Transaction[]): Promise<Transaction[]>;
  rollup(transactions: Transaction[], periodStart: string, periodEnd: string): Promise<SpendRollupResponse>;
  health(): Promise<boolean>;
}

/**
 * HttpKernelClient calls the Common Lisp categorization kernel running
 * at the configured KERNEL_URL (default http://127.0.0.1:4100).
 *
 * The kernel is expected to expose:
 *   POST /classify  — accepts { transactions } and returns classified transactions
 *   POST /rollup    — accepts { transactions, periodStart, periodEnd } and returns spend rollup
 *   GET  /health    — returns 200 when the kernel is available
 */
export class HttpKernelClient implements KernelClient {
  private readonly baseUrl: string;

  constructor(baseUrl: string) {
    this.baseUrl = baseUrl;
  }

  async classify(transactions: Transaction[]): Promise<Transaction[]> {
    const response = await fetch(`${this.baseUrl}/classify`, {
      method: "POST",
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify({ transactions })
    });

    if (!response.ok) {
      throw new Error(`Kernel classify failed: ${response.status} ${response.statusText}`);
    }

    const body = (await response.json()) as { transactions: Transaction[] };
    return body.transactions;
  }

  async rollup(transactions: Transaction[], periodStart: string, periodEnd: string): Promise<SpendRollupResponse> {
    const response = await fetch(`${this.baseUrl}/rollup`, {
      method: "POST",
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify({ transactions, periodStart, periodEnd })
    });

    if (!response.ok) {
      throw new Error(`Kernel rollup failed: ${response.status} ${response.statusText}`);
    }

    return (await response.json()) as SpendRollupResponse;
  }

  async health(): Promise<boolean> {
    try {
      const response = await fetch(`${this.baseUrl}/health`);
      return response.ok;
    } catch {
      return false;
    }
  }
}

/**
 * Category mapping rules used by MockKernelClient when the Common Lisp
 * kernel is not available. Each entry maps a regex pattern (tested against
 * the lowercased merchant name and description) to a category id + label.
 */
const CATEGORY_RULES: Array<{ pattern: RegExp; id: string; label: string }> = [
  { pattern: /albert|billa|lidl|kaufland|tesco/, id: "food-groceries", label: "Groceries" },
  { pattern: /dpp|metro|pid/, id: "transport-public-transit", label: "Public Transit" },
  { pattern: /bolt|uber|taxi/, id: "transport-rideshare", label: "Rideshare" },
  { pattern: /netflix|spotify|hbo/, id: "entertainment-streaming", label: "Streaming" },
  { pattern: /alza|czc|datart/, id: "shopping-electronics", label: "Electronics" },
  { pattern: /restaurace|pizzerie|lokál|fleků|oběd|večeře/, id: "food-dining", label: "Dining" },
  { pattern: /benzina|shell|mol|čerpací/, id: "transport-fuel", label: "Fuel" },
  { pattern: /nájemné|rent|nájem/, id: "housing-rent", label: "Rent" },
  { pattern: /čez|eon|pražské služby|elektřina|plyn/, id: "housing-utilities", label: "Utilities" },
  { pattern: /vodafone|t-mobile|o2|tarif/, id: "bills-telecom", label: "Telecom" }
];

const FALLBACK_CATEGORY = { id: "uncategorized", label: "Uncategorized" };

function matchCategory(transaction: Transaction): { id: string; label: string } {
  const haystack = `${transaction.merchantName ?? ""} ${transaction.description}`.toLowerCase();
  for (const rule of CATEGORY_RULES) {
    if (rule.pattern.test(haystack)) {
      return { id: rule.id, label: rule.label };
    }
  }
  return FALLBACK_CATEGORY;
}

/**
 * MockKernelClient provides simple regex-based transaction categorization
 * and local rollup computation as a fallback when the CL kernel is offline.
 */
export class MockKernelClient implements KernelClient {
  async classify(transactions: Transaction[]): Promise<Transaction[]> {
    return transactions.map((txn) => {
      const { id, label } = matchCategory(txn);
      return { ...txn, categoryId: id, categoryLabel: label };
    });
  }

  async rollup(transactions: Transaction[], periodStart: string, periodEnd: string): Promise<SpendRollupResponse> {
    const totalSpent = transactions.reduce((sum, txn) => sum + txn.amount, 0);
    const periodMs = new Date(periodEnd).getTime() - new Date(periodStart).getTime();
    const periodDays = Math.max(periodMs / (1000 * 60 * 60 * 24), 1);
    const dailyAverage = Math.round((totalSpent / periodDays) * 100) / 100;

    // Build category breakdown
    const categoryMap = new Map<string, { id: string; label: string; total: number; transactionCount: number }>();
    for (const txn of transactions) {
      const catId = txn.categoryId ?? "uncategorized";
      const catLabel = txn.categoryLabel ?? "Uncategorized";
      const existing = categoryMap.get(catId);
      if (existing) {
        existing.total += txn.amount;
        existing.transactionCount += 1;
      } else {
        categoryMap.set(catId, { id: catId, label: catLabel, total: txn.amount, transactionCount: 1 });
      }
    }

    const categoryBreakdown: CategoryBreakdown[] = Array.from(categoryMap.values())
      .map((cat) => ({
        ...cat,
        total: Math.round(cat.total * 100) / 100,
        percentage: totalSpent > 0 ? Math.round((cat.total / totalSpent) * 10000) / 100 : 0
      }))
      .sort((a, b) => b.total - a.total);

    // Build top merchants
    const merchantMap = new Map<string, number>();
    for (const txn of transactions) {
      const name = txn.merchantName ?? "Unknown";
      merchantMap.set(name, (merchantMap.get(name) ?? 0) + txn.amount);
    }
    const topMerchants = Array.from(merchantMap.entries())
      .map(([name, total]) => ({ name, total: Math.round(total * 100) / 100 }))
      .sort((a, b) => b.total - a.total)
      .slice(0, 5);

    // Simple velocity trend: compare first-half vs second-half spending
    const midpoint = new Date((new Date(periodStart).getTime() + new Date(periodEnd).getTime()) / 2);
    let firstHalf = 0;
    let secondHalf = 0;
    for (const txn of transactions) {
      if (new Date(txn.timestamp) < midpoint) {
        firstHalf += txn.amount;
      } else {
        secondHalf += txn.amount;
      }
    }

    let velocityTrend: VelocityTrend = "stable";
    if (secondHalf > firstHalf * 1.15) {
      velocityTrend = "increasing";
    } else if (secondHalf < firstHalf * 0.85) {
      velocityTrend = "decreasing";
    }

    return {
      currencyCode: transactions[0]?.currencyCode ?? "CZK",
      totalSpent: Math.round(totalSpent * 100) / 100,
      periodStart,
      periodEnd,
      dailyAverage,
      velocityTrend,
      categoryBreakdown,
      topMerchants,
      transactionCount: transactions.length
    };
  }

  async health(): Promise<boolean> {
    return true;
  }
}

/**
 * Factory that returns HttpKernelClient when KERNEL_ENABLED is true,
 * otherwise falls back to MockKernelClient for local development.
 */
export function createKernelClient(): KernelClient {
  if (env.KERNEL_ENABLED) {
    return new HttpKernelClient(env.KERNEL_URL);
  }
  return new MockKernelClient();
}
