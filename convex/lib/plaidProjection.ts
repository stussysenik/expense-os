/**
 * Pure projection of Plaid `/accounts/balance/get` + `/liabilities/get` responses
 * into the `accounts` table row shape the reactive `dashboard:snapshot` query reads.
 *
 * Ported from the Fastify `plaidProjection.ts` (credit-only filter, subtype → kind
 * mapping, cent rounding). V8-safe: no `node:` imports, callable from a Convex action.
 * Institution-level sync state / freshness is a Phase 5 concern and is intentionally
 * omitted here — the `accounts` schema only carries per-card debt fields.
 */

export interface PlaidAccountBalance {
  account_id: string;
  balances: {
    current: number | null;
    limit: number | null;
    iso_currency_code: string | null;
    unofficial_currency_code: string | null;
  };
  name: string;
  official_name: string | null;
  subtype: string | null;
  type: string;
}

export interface PlaidCreditLiability {
  account_id: string;
  is_overdue: boolean;
  last_statement_balance: number | null;
  last_statement_issue_date?: string | null;
  minimum_payment_amount: number | null;
  next_payment_due_date: string | null;
}

export interface PlaidItemStatus {
  item: {
    institution_id: string | null;
    institution_name?: string | null;
    item_id: string;
  };
}

/** Matches the `accounts` table columns written by `plaid.writeAccounts`. */
export interface ProjectedAccount {
  accountId: string;
  name: string;
  kind: string;
  currentBalance?: number;
  statementBalance?: number;
  minimumDue?: number;
  dueDate?: string;
  creditLimit?: number;
  currencyCode?: string;
  overdue?: boolean;
  lastStatementDate?: string;
}

function round(value: number): number {
  return Math.round(value * 100) / 100;
}

function optionalRound(value: number | null | undefined): number | undefined {
  return value === null || value === undefined ? undefined : round(value);
}

function currencyCode(account: PlaidAccountBalance): string {
  return account.balances.iso_currency_code ?? account.balances.unofficial_currency_code ?? "USD";
}

function accountName(account: PlaidAccountBalance): string {
  return account.official_name ?? account.name;
}

function accountKind(account: PlaidAccountBalance): string {
  const subtype = account.subtype?.toLowerCase() ?? "";
  if (subtype.includes("line of credit")) {
    return "line_of_credit";
  }
  if (account.type === "credit" && account.balances.limit === null) {
    return "charge_card";
  }
  return "credit_card";
}

/**
 * Merge balances with liabilities by `account_id`, keeping only credit accounts.
 * The dashboard query stores `dueDate` as a bare `YYYY-MM-DD` string (it appends
 * the time itself), so we pass Plaid's `next_payment_due_date` through unchanged.
 */
export function projectAccounts(
  balances: PlaidAccountBalance[],
  liabilities: PlaidCreditLiability[]
): ProjectedAccount[] {
  const liabilityByAccountId = new Map(liabilities.map((l) => [l.account_id, l]));

  return balances
    .filter((account) => account.type === "credit")
    .map((account) => {
      const liability = liabilityByAccountId.get(account.account_id);
      return {
        accountId: account.account_id,
        name: accountName(account),
        kind: accountKind(account),
        currentBalance: optionalRound(account.balances.current),
        statementBalance: optionalRound(liability?.last_statement_balance),
        minimumDue: optionalRound(liability?.minimum_payment_amount),
        dueDate: liability?.next_payment_due_date ?? undefined,
        creditLimit: optionalRound(account.balances.limit),
        currencyCode: currencyCode(account),
        overdue: liability?.is_overdue ?? false,
        lastStatementDate: liability?.last_statement_issue_date ?? undefined
      };
    });
}
