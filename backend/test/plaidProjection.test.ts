import { describe, expect, it } from "vitest";
import { toConnectedInstitution } from "../src/services/plaid/plaidProjection.js";

describe("toConnectedInstitution", () => {
  it("maps Plaid balance and liability fields into the stable debt snapshot shape", () => {
    const institution = toConnectedInstitution({
      itemId: "item_bofa",
      institutionId: "ins_bofa",
      institutionName: "Bank of America",
      linkedAt: "2026-04-03T12:00:00.000Z",
      projectedAt: new Date("2026-04-03T12:05:00.000Z"),
      balances: [
        {
          account_id: "acc_1",
          balances: {
            current: 1362.17,
            limit: 8000,
            iso_currency_code: "USD",
            unofficial_currency_code: null
          },
          mask: "1234",
          name: "Travel Rewards",
          official_name: "Bank of America Travel Rewards Visa Signature",
          subtype: "credit card",
          type: "credit"
        },
        {
          account_id: "loan_1",
          balances: {
            current: 25000,
            limit: null,
            iso_currency_code: "USD",
            unofficial_currency_code: null
          },
          mask: "9876",
          name: "Student Loan",
          official_name: null,
          subtype: "student",
          type: "loan"
        }
      ],
      liabilities: [
        {
          account_id: "acc_1",
          is_overdue: false,
          last_statement_balance: 1440.22,
          minimum_payment_amount: 45,
          next_payment_due_date: "2026-04-15"
        }
      ],
      itemStatus: {
        item: {
          institution_id: "ins_bofa",
          institution_name: "Bank of America",
          item_id: "item_bofa",
          error: null,
          update_type: "background"
        },
        status: {
          transactions: {
            last_successful_update: "2026-04-03T11:59:00.000Z"
          }
        }
      }
    });

    expect(institution.displayName).toBe("Bank of America");
    expect(institution.issuerName).toBe("Bank of America Travel Rewards Visa Signature");
    expect(institution.accounts).toHaveLength(1);
    expect(institution.accounts[0]).toMatchObject({
      displayName: "Bank of America Travel Rewards Visa Signature",
      currentBalance: 1362.17,
      statementBalance: 1440.22,
      minimumDue: 45,
      dueDate: "2026-04-15T00:00:00.000Z",
      creditLimit: 8000,
      overdue: false
    });
  });
});
