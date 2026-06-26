/**
 * Payment-plan projection (build-secure-finance-hub tasks 6.1/6.2).
 *
 * A pure, forward-ordered view of upcoming card obligations built from already-
 * synced account data. No scheduling or payment execution — just "what's due, when,
 * and which one is next" so the app can keep the user ahead of schedule. V8-safe and
 * unit-testable; the Convex query layer supplies `now` and the account rows.
 */

export interface ObligationInput {
  cardId: string;
  cardName: string;
  statementBalance?: number | null;
  minimumDue?: number | null;
  dueDate?: string | null; // YYYY-MM-DD
  overdue?: boolean | null;
}

export type ObligationStatus = "overdue" | "due_soon" | "upcoming";

export interface Obligation {
  cardId: string;
  cardName: string;
  amountDue: number;
  dueDate: string;
  status: ObligationStatus;
  // Whole days until the due date (UTC). Negative when past due.
  leadDays: number;
}

export interface PaymentPlan {
  obligations: Obligation[];
  next: Obligation | null;
}

const DAY_MS = 86_400_000;
const DUE_SOON_DAYS = 7;

function dayIndexUTC(dateMs: number): number {
  return Math.floor(dateMs / DAY_MS);
}

/**
 * Build the ordered obligations list + the focal "next payment".
 *
 * Only cards with a due date and a positive amount due (minimum, else statement
 * balance) are obligations. Ordering is overdue-first (most overdue first), then by
 * soonest due date — so `obligations[0]` is always the most urgent, and that is the
 * focal `next`.
 */
export function buildPaymentPlan(cards: ObligationInput[], now: number): PaymentPlan {
  const today = dayIndexUTC(now);

  const obligations: Obligation[] = cards
    .map((card) => {
      if (!card.dueDate) return null;
      const amountDue = card.minimumDue ?? card.statementBalance ?? 0;
      if (amountDue <= 0) return null;

      const dueDay = dayIndexUTC(Date.parse(`${card.dueDate}T00:00:00Z`));
      const leadDays = dueDay - today;
      const status: ObligationStatus =
        card.overdue || leadDays < 0
          ? "overdue"
          : leadDays <= DUE_SOON_DAYS
            ? "due_soon"
            : "upcoming";

      return {
        cardId: card.cardId,
        cardName: card.cardName,
        amountDue: Math.round(amountDue * 100) / 100,
        dueDate: card.dueDate,
        status,
        leadDays
      };
    })
    .filter((o): o is Obligation => o !== null)
    .sort((a, b) => {
      // Overdue first; within that, soonest (most negative lead) first.
      const aOverdue = a.status === "overdue" ? 0 : 1;
      const bOverdue = b.status === "overdue" ? 0 : 1;
      if (aOverdue !== bOverdue) return aOverdue - bOverdue;
      return a.leadDays - b.leadDays;
    });

  return { obligations, next: obligations[0] ?? null };
}
