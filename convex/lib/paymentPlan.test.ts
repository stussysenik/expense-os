import { describe, expect, it } from "vitest";
import { buildPaymentPlan, type ObligationInput } from "./paymentPlan.js";

const NOW = Date.parse("2026-06-10T12:00:00Z");

const cards: ObligationInput[] = [
  { cardId: "a", cardName: "Past Due Card", minimumDue: 30, dueDate: "2026-06-05" },
  { cardId: "b", cardName: "Soon Card", minimumDue: 50, dueDate: "2026-06-12" },
  { cardId: "c", cardName: "Later Card", statementBalance: 200, dueDate: "2026-07-15" },
  { cardId: "d", cardName: "Nothing Due", minimumDue: 0, dueDate: "2026-06-20" },
  { cardId: "e", cardName: "No Due Date", minimumDue: 40 }
];

describe("buildPaymentPlan", () => {
  it("orders overdue first, then by soonest due, and picks the focal next", () => {
    const { obligations, next } = buildPaymentPlan(cards, NOW);
    expect(obligations.map((o) => o.cardId)).toEqual(["a", "b", "c"]);
    expect(next?.cardId).toBe("a");
  });

  it("excludes cards with no due date or nothing due", () => {
    const { obligations } = buildPaymentPlan(cards, NOW);
    expect(obligations.find((o) => o.cardId === "d")).toBeUndefined();
    expect(obligations.find((o) => o.cardId === "e")).toBeUndefined();
  });

  it("flags overdue / due-soon / upcoming and computes lead days", () => {
    const byId = new Map(buildPaymentPlan(cards, NOW).obligations.map((o) => [o.cardId, o]));
    expect(byId.get("a")).toMatchObject({ status: "overdue", leadDays: -5 });
    expect(byId.get("b")).toMatchObject({ status: "due_soon", leadDays: 2 });
    expect(byId.get("c")).toMatchObject({ status: "upcoming" });
  });

  it("falls back to the statement balance when there is no minimum", () => {
    const c = buildPaymentPlan(cards, NOW).obligations.find((o) => o.cardId === "c");
    expect(c?.amountDue).toBe(200);
  });

  it("treats the Plaid overdue flag as overdue even with a future due date", () => {
    const plan = buildPaymentPlan(
      [{ cardId: "x", cardName: "Flagged", minimumDue: 10, dueDate: "2026-06-30", overdue: true }],
      NOW
    );
    expect(plan.obligations[0]?.status).toBe("overdue");
  });

  it("returns an empty plan and null next when nothing is due", () => {
    expect(buildPaymentPlan([], NOW)).toEqual({ obligations: [], next: null });
  });
});
