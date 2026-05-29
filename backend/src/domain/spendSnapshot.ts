import type {
  CategoryBreakdown,
  ConnectedInstitution,
  SpendSnapshot,
  Transaction
} from "./types.js";
import type { SpendRollupResponse } from "../services/kernel/client.js";
import { buildFreshness } from "./snapshot.js";

/**
 * Assembles a complete SpendSnapshot from kernel-classified data and
 * connected institution metadata. Mirrors how `toDebtSnapshot` works
 * for the debt path, but oriented around spend/expense tracking.
 *
 * @param userId          - The user whose snapshot this represents
 * @param institutions    - Connected banking institutions with debit/checking accounts
 * @param transactions    - Classified transactions returned by the kernel
 * @param categories      - Aggregated category breakdown from the kernel rollup
 * @param rollupData      - Spend rollup computed by the kernel
 * @param generatedAt     - Timestamp of snapshot generation
 */
export function toSpendSnapshot(
  userId: string,
  institutions: ConnectedInstitution[],
  transactions: Transaction[],
  categories: CategoryBreakdown[],
  rollupData: SpendRollupResponse,
  generatedAt: Date = new Date()
): SpendSnapshot {
  const freshness = buildFreshness(institutions, generatedAt);

  const accounts = institutions.flatMap((institution) => institution.accounts);

  return {
    userId,
    generatedAt: generatedAt.toISOString(),
    rollup: {
      currencyCode: rollupData.currencyCode,
      totalSpent: rollupData.totalSpent,
      periodStart: rollupData.periodStart,
      periodEnd: rollupData.periodEnd,
      dailyAverage: rollupData.dailyAverage,
      velocityTrend: rollupData.velocityTrend,
      institutionCount: institutions.length,
      accountCount: accounts.length,
      transactionCount: rollupData.transactionCount
    },
    freshness,
    institutions,
    categories
  };
}
