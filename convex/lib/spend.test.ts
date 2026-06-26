import { describe, expect, it } from "vitest";
import { isPaymentOrTransfer, monthStartUTC, spendForAccount } from "./spend.js";

describe("isPaymentOrTransfer", () => {
  it("flags payments/transfers via the personal-finance-category primary", () => {
    expect(isPaymentOrTransfer({ pfcPrimary: "LOAN_PAYMENTS" })).toBe(true);
    expect(isPaymentOrTransfer({ pfcPrimary: "TRANSFER_OUT" })).toBe(true);
    expect(isPaymentOrTransfer({ pfcPrimary: "FOOD_AND_DRINK" })).toBe(false);
  });

  it("falls back to the legacy hierarchical category", () => {
    expect(isPaymentOrTransfer({ category: ["Payment", "Credit Card"] })).toBe(true);
    expect(isPaymentOrTransfer({ category: ["Transfer", "Internal"] })).toBe(true);
    expect(isPaymentOrTransfer({ category: ["Food and Drink", "Coffee Shop"] })).toBe(false);
    expect(isPaymentOrTransfer({})).toBe(false);
  });
});

describe("spendForAccount", () => {
  const txns = [
    { amount: 42.5, date: "2026-06-10", excludedFromSpend: false }, // purchase, in both windows
    { amount: 10, date: "2026-05-20", excludedFromSpend: false }, // purchase, before this month
    { amount: -150, date: "2026-06-12", excludedFromSpend: true }, // payment, excluded
    { amount: 30, date: "2026-06-15", excludedFromSpend: false }, // purchase, in both windows
    { amount: -5, date: "2026-06-16", excludedFromSpend: false } // refund (negative) ignored
  ];

  it("sums non-excluded positive purchases within each window", () => {
    const result = spendForAccount(txns, "2026-06-01", "2026-06-08");
    expect(result.monthToDate).toBe(72.5); // 42.5 + 30
    expect(result.statementToDate).toBe(72.5); // both on/after 06-08
  });

  it("respects an earlier statement start than the month start", () => {
    const result = spendForAccount(txns, "2026-06-01", "2026-05-15");
    expect(result.monthToDate).toBe(72.5);
    expect(result.statementToDate).toBe(82.5); // adds the 05-20 purchase
  });

  it("zeroes an empty range and handles no statement date", () => {
    expect(spendForAccount([], "2026-06-01", "2026-06-08")).toEqual({
      monthToDate: 0,
      statementToDate: 0
    });
    expect(spendForAccount(txns, "2026-06-01").statementToDate).toBe(0);
  });
});

describe("monthStartUTC", () => {
  it("returns the first of the UTC month", () => {
    expect(monthStartUTC(Date.parse("2026-06-26T18:00:00Z"))).toBe("2026-06-01");
    expect(monthStartUTC(Date.parse("2026-01-01T00:00:00Z"))).toBe("2026-01-01");
  });
});
