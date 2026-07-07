import { describe, expect, it } from 'vitest';
import { computeRollup, RollupAccount } from './rollup';

const NOW = new Date('2026-07-06T00:00:00.000Z');

const accounts: RollupAccount[] = [
  // Due in 4 days → counts toward both the 7- and 30-day windows.
  { currentBalance: 1000, minimumDue: 50, nextPaymentDueDate: '2026-07-10', currencyCode: 'USD' },
  // Due in 19 days → 30-day window only.
  { currentBalance: 2000, minimumDue: 80, nextPaymentDueDate: '2026-07-25', currencyCode: 'USD' },
  // Past due → still owed, but excluded from forward windows and next-due.
  { currentBalance: 500, minimumDue: 30, nextPaymentDueDate: '2026-06-30', currencyCode: 'USD' },
  // No schedule → owed only.
  { currentBalance: 300, minimumDue: null, nextPaymentDueDate: null, currencyCode: 'USD' },
];

describe('computeRollup', () => {
  it('sums current balances as total owed now', () => {
    expect(computeRollup(accounts, NOW, 2).totalOwedNow).toBe(3800);
  });

  it('places minimums in the correct due windows (7 ⊂ 30)', () => {
    const rollup = computeRollup(accounts, NOW, 2);
    expect(rollup.dueWithinSevenDays).toBe(50);
    expect(rollup.dueWithinThirtyDays).toBe(130);
  });

  it('reports the earliest not-yet-passed due date', () => {
    expect(computeRollup(accounts, NOW, 2).nextDueDate).toBe('2026-07-10T00:00:00.000Z');
  });

  it('carries account and institution counts', () => {
    const rollup = computeRollup(accounts, NOW, 2);
    expect(rollup.accountCount).toBe(4);
    expect(rollup.institutionCount).toBe(2);
  });

  it('returns a zeroed, empty rollup when there are no accounts', () => {
    const rollup = computeRollup([], NOW, 0);
    expect(rollup).toEqual({
      currencyCode: 'USD',
      totalOwedNow: 0,
      dueWithinSevenDays: 0,
      dueWithinThirtyDays: 0,
      nextDueDate: null,
      institutionCount: 0,
      accountCount: 0,
    });
  });
});
