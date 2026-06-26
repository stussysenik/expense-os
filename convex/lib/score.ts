/**
 * Derived "Debt Pressure" score (build-secure-finance-hub task 5.4).
 *
 * A faithful port of the Fastify `buildDebtPressureScore` (backend/src/domain/
 * snapshot.ts): a 0–100 internal rollup where higher is worse. It is explicitly
 * NOT a bureau/FICO score — it is computed from connected balances and obligations
 * so the app can explain why the current total feels risky.
 *
 * Inputs come from the already-projected `accounts` rows + the snapshot rollup, so
 * this stays a pure function (V8-safe, unit-testable). One deliberate gap vs.
 * Fastify: `attentionPressure` (stale/reauth connections) is 0 until per-item sync
 * health is modeled in Convex — a healthy connection scored 0 there too, so the
 * arithmetic matches the all-healthy case exactly. Tracked for a later phase.
 */

export interface ScoreAccountInput {
  currentBalance: number;
  creditLimit?: number | null;
  overdue?: boolean | null;
}

export interface ScoreComponent {
  key: string;
  label: string;
  weight: number;
  value: number;
  impact: "positive" | "negative" | "neutral";
}

export interface DerivedScore {
  kind: "debt_pressure";
  label: string;
  source: string;
  value: number;
  status: "available";
  scaleMin: number;
  scaleMax: number;
  direction: "higher_is_worse";
  summary: string;
  components: ScoreComponent[];
}

function clamp(value: number, min: number, max: number): number {
  return Math.min(Math.max(value, min), max);
}

function round(value: number): number {
  return Math.round(value * 100) / 100;
}

/**
 * Compute the derived score from accounts + the near-term-due totals already
 * derived for the snapshot. `dueWithin30` / `totalOwed` are the rollup figures.
 */
export function debtPressureScore(
  accounts: ScoreAccountInput[],
  dueWithin30: number,
  totalOwed: number
): DerivedScore {
  const utilizationRatios = accounts
    .filter((a) => typeof a.creditLimit === "number" && a.creditLimit > 0)
    .map((a) => a.currentBalance / (a.creditLimit as number));
  const averageUtilization =
    utilizationRatios.length > 0
      ? utilizationRatios.reduce((sum, v) => sum + v, 0) / utilizationRatios.length
      : 0;

  const utilizationPressure = clamp(averageUtilization * 140, 0, 100);
  const nearTermPressure = clamp((dueWithin30 / Math.max(totalOwed, 1)) * 240, 0, 100);
  const attentionPressure = 0; // see file header — pending sync-health modeling.
  const overduePressure = accounts.some((a) => a.overdue) ? 100 : 0;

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
    scaleMin: 0,
    scaleMax: 100,
    direction: "higher_is_worse",
    summary:
      "Higher means your current debt shape is putting more pressure on the next few weeks. Not a bureau credit score.",
    components: [
      {
        key: "utilization",
        label: "Revolving utilization",
        weight: 0.4,
        value: round(utilizationPressure),
        impact: utilizationPressure > 60 ? "negative" : "neutral"
      },
      {
        key: "due_30d",
        label: "Due within 30 days",
        weight: 0.25,
        value: round(nearTermPressure),
        impact: nearTermPressure > 55 ? "negative" : "neutral"
      },
      {
        key: "sync_attention",
        label: "Connection health",
        weight: 0.2,
        value: round(attentionPressure),
        impact: attentionPressure > 0 ? "negative" : "positive"
      },
      {
        key: "overdue",
        label: "Overdue accounts",
        weight: 0.15,
        value: round(overduePressure),
        impact: overduePressure > 0 ? "negative" : "positive"
      }
    ]
  };
}
