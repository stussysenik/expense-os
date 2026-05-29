export type ProviderKind = "plaid" | "mx" | "manual" | "direct";
export type AccountKind = "charge_card" | "credit_card" | "line_of_credit" | "loan" | "debit_card" | "checking_account";
export type SyncState = "live" | "background" | "stale" | "reauth_required";
export type FreshnessStatus = "live" | "recent" | "delayed" | "stale";
export type ScoreKind = "debt_pressure" | "bureau_fico" | "bureau_vantagescore" | "cashflow_risk";
export type ScoreStatus = "available" | "needs_provider" | "insufficient_data";
export type ScoreDirection = "higher_is_better" | "higher_is_worse";
export type ScoreImpact = "positive" | "negative" | "neutral";

export interface ConnectedAccount {
  id: string;
  displayName: string;
  kind: AccountKind;
  currentBalance: number;
  statementBalance?: number;
  minimumDue?: number;
  dueDate?: string;
  creditLimit?: number;
  updatedAt: string;
  currencyCode: string;
  overdue: boolean;
}

export interface ConnectedInstitution {
  id: string;
  displayName: string;
  issuerName: string;
  provider: ProviderKind;
  syncState: SyncState;
  lastSuccessfulRefresh: string;
  currencyCode: string;
  accounts: ConnectedAccount[];
}

export interface Rollup {
  currencyCode: string;
  totalOwedNow: number;
  dueWithinSevenDays: number;
  dueWithinThirtyDays: number;
  nextDueDate?: string;
  institutionCount: number;
  accountCount: number;
}

export interface DataFreshness {
  status: FreshnessStatus;
  oldestInstitutionSync?: string;
  newestInstitutionSync?: string;
  institutionsNeedingAttention: number;
}

export interface ScoreComponent {
  key: string;
  label: string;
  weight: number;
  value: number;
  impact: ScoreImpact;
  detail: string;
}

export interface ScoreCard {
  kind: ScoreKind;
  label: string;
  source: string;
  value: number | null;
  status: ScoreStatus;
  updatedAt: string | null;
  scaleMin: number;
  scaleMax: number;
  direction: ScoreDirection;
  summary: string;
  detail: string;
  differences: string[];
  components: ScoreComponent[];
}

export interface DebtSnapshot {
  userId: string;
  generatedAt: string;
  rollup: Rollup;
  freshness: DataFreshness;
  institutions: ConnectedInstitution[];
  scores: ScoreCard[];
}

export interface LinkTokenRequest {
  userId: string;
}

export interface LinkTokenResponse {
  provider: "plaid";
  mode: "mock" | "live";
  linkToken: string;
  expiration: string;
  redirectUri?: string;
}

export interface PublicTokenExchangeRequest {
  userId: string;
  publicToken: string;
}

export interface PublicTokenExchangeResponse {
  provider: "plaid";
  mode: "mock" | "live";
  itemId: string;
  institutionId: string;
  institutionName?: string;
  linkedAt?: string;
}

export interface PlaidLinkedItem {
  userId: string;
  accessToken: string;
  itemId: string;
  institutionId: string;
  institutionName?: string;
  linkedAt: string;
}

export type VelocityTrend = "increasing" | "stable" | "decreasing";

export interface Transaction {
  id: string;
  accountId: string;
  amount: number;
  currencyCode: string;
  description: string;
  merchantName?: string;
  categoryId?: string;
  categoryLabel?: string;
  timestamp: string;
}

export interface CategoryBreakdown {
  id: string;
  label: string;
  total: number;
  transactionCount: number;
  percentage: number;
}

export interface SpendRollup {
  currencyCode: string;
  totalSpent: number;
  periodStart: string;
  periodEnd: string;
  dailyAverage: number;
  velocityTrend: VelocityTrend;
  institutionCount: number;
  accountCount: number;
  transactionCount: number;
}

export interface SpendSnapshot {
  userId: string;
  generatedAt: string;
  rollup: SpendRollup;
  freshness: DataFreshness;
  institutions: ConnectedInstitution[];
  categories: CategoryBreakdown[];
}
