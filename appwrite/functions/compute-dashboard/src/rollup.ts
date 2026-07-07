// Pure debt-rollup projection — the product's north-star math ("what you owe now"
// and the upcoming due windows). Kept free of Appwrite/Plaid so it is unit-testable.

export interface RollupAccount {
  currentBalance: number;
  minimumDue: number | null;
  nextPaymentDueDate: string | null; // ISO-8601, or null when unknown
  currencyCode: string;
}

export interface Rollup {
  currencyCode: string;
  totalOwedNow: number;
  dueWithinSevenDays: number;
  dueWithinThirtyDays: number;
  nextDueDate: string | null;
  institutionCount: number;
  accountCount: number;
}

const DAY_MS = 24 * 60 * 60 * 1000;

/**
 * Projects debt accounts into the dashboard rollup.
 *
 * - `totalOwedNow` sums current balances.
 * - A minimum due lands in the 7-day window when its due date is within 7 days of
 *   `now`; every 7-day amount is also within the 30-day window (7 ⊂ 30).
 * - `nextDueDate` is the earliest not-yet-passed due date.
 * - Past-due dates do not count toward the forward-looking windows or `nextDueDate`.
 */
export function computeRollup(
  accounts: RollupAccount[],
  now: Date,
  institutionCount: number
): Rollup {
  const in7 = new Date(now.getTime() + 7 * DAY_MS);
  const in30 = new Date(now.getTime() + 30 * DAY_MS);

  let totalOwedNow = 0;
  let dueWithinSevenDays = 0;
  let dueWithinThirtyDays = 0;
  let nextDue: Date | null = null;

  for (const account of accounts) {
    totalOwedNow += account.currentBalance ?? 0;

    if (!account.nextPaymentDueDate) continue;
    const due = new Date(account.nextPaymentDueDate);
    if (Number.isNaN(due.getTime()) || due < now) continue;

    const minimum = account.minimumDue ?? 0;
    if (due <= in30) {
      dueWithinThirtyDays += minimum;
      if (due <= in7) dueWithinSevenDays += minimum;
    }
    if (nextDue === null || due < nextDue) nextDue = due;
  }

  return {
    currencyCode: accounts[0]?.currencyCode ?? 'USD',
    totalOwedNow,
    dueWithinSevenDays,
    dueWithinThirtyDays,
    nextDueDate: nextDue ? nextDue.toISOString() : null,
    institutionCount,
    accountCount: accounts.length,
  };
}
