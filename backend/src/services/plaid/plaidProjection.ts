import type { ConnectedAccount, ConnectedInstitution } from "../../domain/types.js";

export interface PlaidAccountBalance {
  account_id: string;
  balances: {
    current: number | null;
    limit: number | null;
    iso_currency_code: string | null;
    unofficial_currency_code: string | null;
  };
  mask: string | null;
  name: string;
  official_name: string | null;
  subtype: string | null;
  type: string;
}

export interface PlaidCreditLiability {
  account_id: string;
  is_overdue: boolean;
  last_statement_balance: number | null;
  minimum_payment_amount: number | null;
  next_payment_due_date: string | null;
}

export interface PlaidItemStatus {
  item: {
    institution_id: string | null;
    institution_name?: string | null;
    item_id: string;
    error?: {
      error_code?: string | null;
    } | null;
    update_type?: string | null;
  };
  status?: {
    transactions?: {
      last_successful_update?: string | null;
    } | null;
  } | null;
}

export interface PlaidInstitutionProjectionInput {
  itemId: string;
  institutionId: string;
  institutionName?: string;
  linkedAt: string;
  balances: PlaidAccountBalance[];
  liabilities: PlaidCreditLiability[];
  itemStatus?: PlaidItemStatus;
  projectedAt?: Date;
}

function round(value: number): number {
  return Math.round(value * 100) / 100;
}

function currencyCode(account: PlaidAccountBalance): string {
  return account.balances.iso_currency_code ?? account.balances.unofficial_currency_code ?? "USD";
}

function accountName(account: PlaidAccountBalance): string {
  return account.official_name ?? account.name;
}

function accountKind(account: PlaidAccountBalance): ConnectedAccount["kind"] {
  const subtype = account.subtype?.toLowerCase() ?? "";
  if (subtype.includes("line of credit")) {
    return "line_of_credit";
  }

  if (account.type === "credit" && account.balances.limit === null) {
    return "charge_card";
  }

  return "credit_card";
}

function syncState(input: PlaidInstitutionProjectionInput): ConnectedInstitution["syncState"] {
  const errorCode = input.itemStatus?.item.error?.error_code?.toUpperCase();
  if (errorCode && (errorCode.includes("LOGIN_REQUIRED") || errorCode.includes("CONSENT") || errorCode.includes("REVOKED"))) {
    return "reauth_required";
  }

  return "live";
}

export function toConnectedInstitution(input: PlaidInstitutionProjectionInput): ConnectedInstitution {
  const liabilityByAccountId = new Map(input.liabilities.map((liability) => [liability.account_id, liability]));
  const accounts = input.balances
    .filter((account) => account.type === "credit")
    .map<ConnectedAccount>((account) => {
      const liability = liabilityByAccountId.get(account.account_id);
      const dueDate = liability?.next_payment_due_date ? `${liability.next_payment_due_date}T00:00:00.000Z` : undefined;

      return {
        id: account.account_id,
        displayName: accountName(account),
        kind: accountKind(account),
        currentBalance: round(account.balances.current ?? 0),
        statementBalance: liability?.last_statement_balance === null || liability?.last_statement_balance === undefined
          ? undefined
          : round(liability.last_statement_balance),
        minimumDue: liability?.minimum_payment_amount === null || liability?.minimum_payment_amount === undefined
          ? undefined
          : round(liability.minimum_payment_amount),
        dueDate,
        creditLimit: account.balances.limit === null || account.balances.limit === undefined
          ? undefined
          : round(account.balances.limit),
        updatedAt: input.projectedAt?.toISOString() ?? new Date().toISOString(),
        currencyCode: currencyCode(account),
        overdue: liability?.is_overdue ?? false
      };
    });

  const institutionName =
    input.itemStatus?.item.institution_name ??
    input.institutionName ??
    input.institutionId;

  return {
    id: input.itemId,
    displayName: institutionName,
    issuerName: accounts.length === 1 ? accounts[0]!.displayName : `${accounts.length} linked cards`,
    provider: "plaid",
    syncState: syncState(input),
    lastSuccessfulRefresh:
      input.itemStatus?.status?.transactions?.last_successful_update ??
      input.projectedAt?.toISOString() ??
      input.linkedAt,
    currencyCode: accounts[0]?.currencyCode ?? "USD",
    accounts
  };
}

export function toUnavailableInstitution(input: {
  itemId: string;
  institutionId: string;
  institutionName?: string;
  linkedAt: string;
  errorMessage: string;
}): ConnectedInstitution {
  const error = input.errorMessage.toUpperCase();
  const requiresReauth = error.includes("LOGIN_REQUIRED") || error.includes("CONSENT") || error.includes("REVOKED");

  return {
    id: input.itemId,
    displayName: input.institutionName ?? input.institutionId,
    issuerName: "Needs refresh",
    provider: "plaid",
    syncState: requiresReauth ? "reauth_required" : "stale",
    lastSuccessfulRefresh: input.linkedAt,
    currencyCode: "USD",
    accounts: []
  };
}
