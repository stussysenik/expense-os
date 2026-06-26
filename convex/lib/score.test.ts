import { describe, expect, it } from "vitest";
import { debtPressureScore } from "./score.js";

describe("debtPressureScore", () => {
  it("is 0 with no accounts and no obligations", () => {
    const score = debtPressureScore([], 0, 0);
    expect(score.value).toBe(0);
    expect(score.status).toBe("available");
    expect(score.direction).toBe("higher_is_worse");
  });

  it("weights utilization at 0.4 (avg util * 140, clamped)", () => {
    // One card at 50% utilization, no near-term due, not overdue.
    const score = debtPressureScore([{ currentBalance: 500, creditLimit: 1000 }], 0, 500);
    // utilizationPressure = clamp(0.5 * 140, 0, 100) = 70; weighted = 70 * 0.4 = 28
    expect(score.value).toBe(28);
    expect(score.components.find((c) => c.key === "utilization")?.value).toBe(70);
  });

  it("adds the overdue component (100 * 0.15) when any account is overdue", () => {
    const clean = debtPressureScore([{ currentBalance: 100, creditLimit: 1000 }], 0, 100);
    const overdue = debtPressureScore(
      [{ currentBalance: 100, creditLimit: 1000, overdue: true }],
      0,
      100
    );
    expect(overdue.value - clean.value).toBeCloseTo(15, 5);
  });

  it("labels itself as a non-bureau internal model", () => {
    const score = debtPressureScore([], 0, 0);
    expect(score.source).toBe("ExpenseOS internal model");
    expect(score.summary).toMatch(/not a bureau/i);
  });
});
