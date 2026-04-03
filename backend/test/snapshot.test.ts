import { describe, expect, it } from "vitest";
import { toDebtSnapshot } from "../src/domain/snapshot.js";
import { mockInstitutionsByUser } from "../src/domain/mockData.js";

describe("toDebtSnapshot", () => {
  it("builds one sacred total and exposes separated score families", () => {
    const snapshot = toDebtSnapshot("demo-user", mockInstitutionsByUser["demo-user"], new Date("2026-04-03T12:00:00.000Z"));

    expect(snapshot.rollup.totalOwedNow).toBe(4778.29);
    expect(snapshot.rollup.dueWithinSevenDays).toBe(120);
    expect(snapshot.rollup.dueWithinThirtyDays).toBe(200);
    expect(snapshot.scores).toHaveLength(4);
    expect(snapshot.scores.find((score) => score.kind === "debt_pressure")?.status).toBe("available");
    expect(snapshot.scores.find((score) => score.kind === "bureau_fico")?.status).toBe("needs_provider");
    expect(snapshot.scores.find((score) => score.kind === "bureau_vantagescore")?.status).toBe("needs_provider");
  });
});
