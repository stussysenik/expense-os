import type { ConnectedInstitution } from "./types.js";

function isoDate(offsetSeconds: number): string {
  return new Date(Date.now() + offsetSeconds * 1000).toISOString();
}

export const mockInstitutionsByUser: Record<string, ConnectedInstitution[]> = {
  "demo-user": [
    {
      id: "amex",
      displayName: "American Express",
      issuerName: "Amex Blue Cash",
      provider: "plaid",
      syncState: "live",
      lastSuccessfulRefresh: isoDate(-120),
      currencyCode: "USD",
      accounts: [
        {
          id: "amex-gold",
          displayName: "Dining + travel",
          kind: "charge_card",
          currentBalance: 2481.2,
          statementBalance: 2264.12,
          minimumDue: 120,
          dueDate: isoDate(4 * 86_400),
          updatedAt: isoDate(-75),
          currencyCode: "USD",
          overdue: false
        }
      ]
    },
    {
      id: "bofa",
      displayName: "Bank of America",
      issuerName: "Discover Student",
      provider: "plaid",
      syncState: "live",
      lastSuccessfulRefresh: isoDate(-450),
      currencyCode: "USD",
      accounts: [
        {
          id: "bofa-travel",
          displayName: "Everyday spend",
          kind: "credit_card",
          currentBalance: 1362.17,
          statementBalance: 1440.22,
          minimumDue: 45,
          dueDate: isoDate(12 * 86_400),
          creditLimit: 8000,
          updatedAt: isoDate(-300),
          currencyCode: "USD",
          overdue: false
        }
      ]
    },
    {
      id: "bilt",
      displayName: "Bilt",
      issuerName: "Bilt Mastercard",
      provider: "plaid",
      syncState: "background",
      lastSuccessfulRefresh: isoDate(-900),
      currencyCode: "USD",
      accounts: [
        {
          id: "bilt-card",
          displayName: "Rent + neighborhood",
          kind: "credit_card",
          currentBalance: 934.92,
          statementBalance: 901.73,
          minimumDue: 35,
          dueDate: isoDate(18 * 86_400),
          creditLimit: 5500,
          updatedAt: isoDate(-640),
          currencyCode: "USD",
          overdue: false
        }
      ]
    }
  ]
};
