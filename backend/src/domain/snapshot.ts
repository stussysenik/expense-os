import type {
  ConnectedAccount,
  ConnectedInstitution,
  DataFreshness,
  DebtSnapshot,
  FreshnessStatus,
  Rollup,
  ScoreCard,
  ScoreComponent
} from "./types.js";

function clamp(value: number, min: number, max: number): number {
  return Math.min(Math.max(value, min), max);
}

function round(value: number): number {
  return Math.round(value * 100) / 100;
}

function nextDueDate(accounts: ConnectedAccount[]): string | undefined {
  return accounts
    .map((account) => account.dueDate)
    .filter((value): value is string => Boolean(value))
    .sort()[0];
}

export function buildFreshness(institutions: ConnectedInstitution[], generatedAt: Date): DataFreshness {
  const refreshDates = institutions.map((institution) => new Date(institution.lastSuccessfulRefresh).getTime());
  const oldest = refreshDates.length > 0 ? new Date(Math.min(...refreshDates)) : undefined;
  const newest = refreshDates.length > 0 ? new Date(Math.max(...refreshDates)) : undefined;
  const institutionsNeedingAttention = institutions.filter((institution) => institution.syncState === "stale" || institution.syncState === "reauth_required").length;

  let status: FreshnessStatus = "stale";
  if (institutionsNeedingAttention > 0) {
    status = "stale";
  } else if (oldest) {
    const ageSeconds = (generatedAt.getTime() - oldest.getTime()) / 1000;
    if (ageSeconds < 900) {
      status = "live";
    } else if (ageSeconds < 7200) {
      status = "recent";
    } else if (ageSeconds < 21_600) {
      status = "delayed";
    } else {
      status = "stale";
    }
  }

  return {
    status,
    oldestInstitutionSync: oldest?.toISOString(),
    newestInstitutionSync: newest?.toISOString(),
    institutionsNeedingAttention
  };
}

function buildRollup(institutions: ConnectedInstitution[], generatedAt: Date): Rollup {
  const accounts = institutions.flatMap((institution) => institution.accounts);
  const start = new Date(generatedAt);
  start.setUTCHours(0, 0, 0, 0);

  const sevenDayCutoff = new Date(start);
  sevenDayCutoff.setUTCDate(sevenDayCutoff.getUTCDate() + 7);

  const thirtyDayCutoff = new Date(start);
  thirtyDayCutoff.setUTCDate(thirtyDayCutoff.getUTCDate() + 30);

  const totalOwedNow = round(accounts.reduce((sum, account) => sum + account.currentBalance, 0));
  const dueWithinSevenDays = round(
    accounts.reduce((sum, account) => {
      if (!account.minimumDue || !account.dueDate) {
        return sum;
      }

      return new Date(account.dueDate) <= sevenDayCutoff ? sum + account.minimumDue : sum;
    }, 0)
  );
  const dueWithinThirtyDays = round(
    accounts.reduce((sum, account) => {
      if (!account.minimumDue || !account.dueDate) {
        return sum;
      }

      return new Date(account.dueDate) <= thirtyDayCutoff ? sum + account.minimumDue : sum;
    }, 0)
  );

  return {
    currencyCode: institutions[0]?.currencyCode ?? "USD",
    totalOwedNow,
    dueWithinSevenDays,
    dueWithinThirtyDays,
    nextDueDate: nextDueDate(accounts),
    institutionCount: institutions.length,
    accountCount: accounts.length
  };
}

function scoreComponent(
  key: string,
  label: string,
  weight: number,
  value: number,
  impact: ScoreComponent["impact"],
  detail: string
): ScoreComponent {
  return {
    key,
    label,
    weight,
    value: round(value),
    impact,
    detail
  };
}

function buildDebtPressureScore(
  institutions: ConnectedInstitution[],
  rollup: Rollup,
  freshness: DataFreshness,
  generatedAt: Date
): ScoreCard {
  const accounts = institutions.flatMap((institution) => institution.accounts);
  const utilizationRatios = accounts
    .filter((account) => typeof account.creditLimit === "number" && account.creditLimit > 0)
    .map((account) => account.currentBalance / account.creditLimit!);

  const averageUtilization = utilizationRatios.length > 0
    ? utilizationRatios.reduce((sum, value) => sum + value, 0) / utilizationRatios.length
    : 0;

  const utilizationPressure = clamp(averageUtilization * 140, 0, 100);
  const nearTermPressure = clamp((rollup.dueWithinThirtyDays / Math.max(rollup.totalOwedNow, 1)) * 240, 0, 100);
  const attentionPressure = clamp(
    institutions.length > 0 ? (freshness.institutionsNeedingAttention / institutions.length) * 100 : 0,
    0,
    100
  );
  const overduePressure = accounts.some((account) => account.overdue) ? 100 : 0;

  const weightedPressure =
    utilizationPressure * 0.4 +
    nearTermPressure * 0.25 +
    attentionPressure * 0.2 +
    overduePressure * 0.15;

  return {
    kind: "debt_pressure",
    label: "Debt Pressure Score",
    source: "ExpenseOS internal model",
    value: round(weightedPressure),
    status: "available",
    updatedAt: generatedAt.toISOString(),
    scaleMin: 0,
    scaleMax: 100,
    direction: "higher_is_worse",
    summary: "Higher means your current debt shape is putting more pressure on the next few weeks.",
    detail: "This is not a bureau credit score. It is an internal rollup of utilization, near-term required payments, stale connections, and overdue state so the app can explain why the total owed feels risky right now.",
    differences: [
      "Unlike FICO and VantageScore, this uses connected account balances and due obligations instead of bureau report-only data.",
      "This score is designed for debt management and cash pressure, not lender underwriting."
    ],
    components: [
      scoreComponent(
        "utilization",
        "Revolving utilization",
        0.4,
        utilizationPressure,
        utilizationPressure > 60 ? "negative" : "neutral",
        "High card utilization usually makes the current debt load more fragile."
      ),
      scoreComponent(
        "due_30d",
        "Due within 30 days",
        0.25,
        nearTermPressure,
        nearTermPressure > 55 ? "negative" : "neutral",
        "A high share of minimums due soon raises short-term payment pressure."
      ),
      scoreComponent(
        "sync_attention",
        "Connection health",
        0.2,
        attentionPressure,
        attentionPressure > 0 ? "negative" : "positive",
        "If institutions are stale or need re-auth, the total is less trustworthy."
      ),
      scoreComponent(
        "overdue",
        "Overdue accounts",
        0.15,
        overduePressure,
        overduePressure > 0 ? "negative" : "positive",
        "Overdue obligations are treated as the strongest warning sign."
      )
    ]
  };
}

function unavailableScore(
  kind: ScoreCard["kind"],
  label: string,
  source: string,
  scaleMin: number,
  scaleMax: number,
  direction: ScoreCard["direction"],
  summary: string,
  detail: string,
  differences: string[],
  status: ScoreCard["status"]
): ScoreCard {
  return {
    kind,
    label,
    source,
    value: null,
    status,
    updatedAt: null,
    scaleMin,
    scaleMax,
    direction,
    summary,
    detail,
    differences,
    components: []
  };
}

function buildScoreCards(
  institutions: ConnectedInstitution[],
  rollup: Rollup,
  freshness: DataFreshness,
  generatedAt: Date
): ScoreCard[] {
  return [
    buildDebtPressureScore(institutions, rollup, freshness, generatedAt),
    unavailableScore(
      "bureau_fico",
      "FICO Score",
      "Bureau-authorized provider",
      300,
      850,
      "higher_is_better",
      "FICO is the classic lender-facing bureau score family and should never be guessed from Plaid balances.",
      "To surface a real FICO Score you need a bureau-authorized provider or direct consumer permission flow. Bank aggregation alone is not enough.",
      [
        "FICO is based on credit report data, not just live card balances.",
        "Different lenders can use different FICO versions, so one user can have more than one valid FICO score."
      ],
      "needs_provider"
    ),
    unavailableScore(
      "bureau_vantagescore",
      "VantageScore",
      "Bureau-authorized provider",
      300,
      850,
      "higher_is_better",
      "VantageScore is a separate bureau score family with different model behavior and should be labeled separately from FICO.",
      "This also requires bureau data. It cannot be reconstructed faithfully from bank login data alone.",
      [
        "VantageScore and FICO often use the same 300-850 style range, but they are not interchangeable models.",
        "VantageScore tends to emphasize model inclusivity differently and may score thinner files that other models cannot."
      ],
      "needs_provider"
    ),
    unavailableScore(
      "cashflow_risk",
      "Cash-Flow Risk",
      "Bank-data underwriting model",
      0,
      100,
      "higher_is_worse",
      "A bank-data or lender cash-flow score is different again: it uses transactions, balances, and income cadence rather than bureau-only files.",
      "This can be computed later when we ingest transaction history and recurring-income signals.",
      [
        "Cash-flow risk is useful for budgeting, line assignment, and delinquency prediction, but it is not a bureau credit score.",
        "This family becomes meaningful only after transaction classification and recurring-income detection are in place."
      ],
      "insufficient_data"
    )
  ];
}

export function toDebtSnapshot(userId: string, institutions: ConnectedInstitution[], generatedAt = new Date()): DebtSnapshot {
  const rollup = buildRollup(institutions, generatedAt);
  const freshness = buildFreshness(institutions, generatedAt);

  return {
    userId,
    generatedAt: generatedAt.toISOString(),
    rollup,
    freshness,
    institutions,
    scores: buildScoreCards(institutions, rollup, freshness, generatedAt)
  };
}
