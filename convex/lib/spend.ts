/**
 * Spend classification + aggregation (build-secure-finance-hub tasks 5.1/5.3).
 *
 * Pure, V8-safe, unit-testable. `isPaymentOrTransfer` decides the persisted
 * `excludedFromSpend` flag at sync time; `spendForAccount` rolls non-excluded
 * purchases into per-card statement-to-date and month-to-date totals. All dates are
 * `YYYY-MM-DD` strings, which sort lexicographically, so window comparisons are
 * plain string `>=`.
 */

const PAYMENT_TRANSFER_PRIMARY = new Set(["TRANSFER_IN", "TRANSFER_OUT", "LOAN_PAYMENTS"]);

function round(value: number): number {
  return Math.round(value * 100) / 100;
}

/**
 * True when a transaction is a payment/transfer (excluded from spend). Checks the
 * Plaid personal-finance-category primary first, then falls back to the legacy
 * hierarchical category array.
 */
export function isPaymentOrTransfer(input: {
  category?: string[] | null;
  pfcPrimary?: string | null;
}): boolean {
  const primary = input.pfcPrimary?.toUpperCase() ?? "";
  if (PAYMENT_TRANSFER_PRIMARY.has(primary)) return true;

  return (input.category ?? []).some((c) => {
    const lower = c.toLowerCase();
    return lower.includes("payment") || lower.includes("transfer");
  });
}

export interface SpendTxn {
  amount: number;
  date: string;
  excludedFromSpend: boolean;
}

export interface SpendWindow {
  monthToDate: number;
  statementToDate: number;
}

/**
 * Sum purchase spend for one card over two windows. A purchase is a non-excluded
 * transaction with a positive amount (Plaid credit-card outflows are positive;
 * payments/refunds are negative or category-excluded, so they don't inflate spend).
 */
export function spendForAccount(
  txns: SpendTxn[],
  monthStart: string,
  statementStart?: string
): SpendWindow {
  let monthToDate = 0;
  let statementToDate = 0;

  for (const txn of txns) {
    if (txn.excludedFromSpend || txn.amount <= 0) continue;
    if (txn.date >= monthStart) monthToDate += txn.amount;
    if (statementStart && txn.date >= statementStart) statementToDate += txn.amount;
  }

  return { monthToDate: round(monthToDate), statementToDate: round(statementToDate) };
}

/** First day of the UTC month containing `now`, as a `YYYY-MM-DD` string. */
export function monthStartUTC(now: number): string {
  return `${new Date(now).toISOString().slice(0, 7)}-01`;
}
