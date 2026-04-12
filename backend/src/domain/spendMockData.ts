import type { ConnectedInstitution, Transaction } from "./types.js";

function isoDate(offsetSeconds: number): string {
  return new Date(Date.now() + offsetSeconds * 1000).toISOString();
}

const DAY = 86_400;

export const mockSpendDataByUser: Record<string, { institutions: ConnectedInstitution[]; transactions: Transaction[] }> = {
  "demo-user": {
    institutions: [
      {
        id: "fio-banka",
        displayName: "Fio banka",
        issuerName: "Běžný účet",
        provider: "direct",
        syncState: "live",
        lastSuccessfulRefresh: isoDate(-180),
        currencyCode: "CZK",
        accounts: [
          {
            id: "fio-debit",
            displayName: "Běžný účet",
            kind: "debit_card",
            currentBalance: 34_520.50,
            updatedAt: isoDate(-180),
            currencyCode: "CZK",
            overdue: false
          }
        ]
      },
      {
        id: "komercni-banka",
        displayName: "Komerční banka",
        issuerName: "Osobní účet",
        provider: "direct",
        syncState: "live",
        lastSuccessfulRefresh: isoDate(-300),
        currencyCode: "CZK",
        accounts: [
          {
            id: "kb-checking",
            displayName: "Osobní účet",
            kind: "checking_account",
            currentBalance: 52_180.00,
            updatedAt: isoDate(-300),
            currencyCode: "CZK",
            overdue: false
          }
        ]
      }
    ],
    transactions: [
      // Fio banka transactions (15)
      {
        id: "fio-txn-001",
        accountId: "fio-debit",
        amount: 487.00,
        currencyCode: "CZK",
        description: "Albert hypermarket - potraviny",
        merchantName: "Albert",
        timestamp: isoDate(-2 * DAY)
      },
      {
        id: "fio-txn-002",
        accountId: "fio-debit",
        amount: 32.00,
        currencyCode: "CZK",
        description: "DPP - jízdenka MHD",
        merchantName: "DPP",
        timestamp: isoDate(-2 * DAY)
      },
      {
        id: "fio-txn-003",
        accountId: "fio-debit",
        amount: 259.00,
        currencyCode: "CZK",
        description: "Netflix mesíční předplatné",
        merchantName: "Netflix",
        timestamp: isoDate(-4 * DAY)
      },
      {
        id: "fio-txn-004",
        accountId: "fio-debit",
        amount: 3_490.00,
        currencyCode: "CZK",
        description: "Alza.cz - USB-C hub",
        merchantName: "Alza",
        timestamp: isoDate(-5 * DAY)
      },
      {
        id: "fio-txn-005",
        accountId: "fio-debit",
        amount: 520.00,
        currencyCode: "CZK",
        description: "Restaurace U Fleků - oběd",
        merchantName: "Restaurace U Fleků",
        timestamp: isoDate(-6 * DAY)
      },
      {
        id: "fio-txn-006",
        accountId: "fio-debit",
        amount: 1_120.00,
        currencyCode: "CZK",
        description: "Benzina - Natural 95",
        merchantName: "Benzina",
        timestamp: isoDate(-7 * DAY)
      },
      {
        id: "fio-txn-007",
        accountId: "fio-debit",
        amount: 345.00,
        currencyCode: "CZK",
        description: "Albert hypermarket - nákup",
        merchantName: "Albert",
        timestamp: isoDate(-9 * DAY)
      },
      {
        id: "fio-txn-008",
        accountId: "fio-debit",
        amount: 40.00,
        currencyCode: "CZK",
        description: "DPP - jízdenka PID",
        merchantName: "DPP",
        timestamp: isoDate(-10 * DAY)
      },
      {
        id: "fio-txn-009",
        accountId: "fio-debit",
        amount: 680.00,
        currencyCode: "CZK",
        description: "Billa - týdenní nákup",
        merchantName: "Billa",
        timestamp: isoDate(-12 * DAY)
      },
      {
        id: "fio-txn-010",
        accountId: "fio-debit",
        amount: 390.00,
        currencyCode: "CZK",
        description: "Pizzerie Grosseto - večeře",
        merchantName: "Pizzerie Grosseto",
        timestamp: isoDate(-14 * DAY)
      },
      {
        id: "fio-txn-011",
        accountId: "fio-debit",
        amount: 1_450.00,
        currencyCode: "CZK",
        description: "Benzina - nafta",
        merchantName: "Benzina",
        timestamp: isoDate(-16 * DAY)
      },
      {
        id: "fio-txn-012",
        accountId: "fio-debit",
        amount: 215.00,
        currencyCode: "CZK",
        description: "Kaufland - potraviny",
        merchantName: "Kaufland",
        timestamp: isoDate(-18 * DAY)
      },
      {
        id: "fio-txn-013",
        accountId: "fio-debit",
        amount: 32.00,
        currencyCode: "CZK",
        description: "DPP - metro jízdenka",
        merchantName: "DPP",
        timestamp: isoDate(-20 * DAY)
      },
      {
        id: "fio-txn-014",
        accountId: "fio-debit",
        amount: 750.00,
        currencyCode: "CZK",
        description: "Albert - velký nákup",
        merchantName: "Albert",
        timestamp: isoDate(-23 * DAY)
      },
      {
        id: "fio-txn-015",
        accountId: "fio-debit",
        amount: 420.00,
        currencyCode: "CZK",
        description: "Lokál Dlouháááá - oběd",
        merchantName: "Lokál Dlouháááá",
        timestamp: isoDate(-26 * DAY)
      },

      // Komerční banka transactions (10)
      {
        id: "kb-txn-001",
        accountId: "kb-checking",
        amount: 562.00,
        currencyCode: "CZK",
        description: "Lidl - potraviny",
        merchantName: "Lidl",
        timestamp: isoDate(-1 * DAY)
      },
      {
        id: "kb-txn-002",
        accountId: "kb-checking",
        amount: 89.00,
        currencyCode: "CZK",
        description: "Bolt - jízda Vinohrady",
        merchantName: "Bolt",
        timestamp: isoDate(-3 * DAY)
      },
      {
        id: "kb-txn-003",
        accountId: "kb-checking",
        amount: 15_000.00,
        currencyCode: "CZK",
        description: "Nájemné - byt Vinohrady",
        merchantName: "Rent",
        timestamp: isoDate(-5 * DAY)
      },
      {
        id: "kb-txn-004",
        accountId: "kb-checking",
        amount: 2_340.00,
        currencyCode: "CZK",
        description: "ČEZ - elektřina měsíční",
        merchantName: "ČEZ",
        timestamp: isoDate(-6 * DAY)
      },
      {
        id: "kb-txn-005",
        accountId: "kb-checking",
        amount: 169.00,
        currencyCode: "CZK",
        description: "Spotify Premium předplatné",
        merchantName: "Spotify",
        timestamp: isoDate(-8 * DAY)
      },
      {
        id: "kb-txn-006",
        accountId: "kb-checking",
        amount: 430.00,
        currencyCode: "CZK",
        description: "Tesco - nákup potravin",
        merchantName: "Tesco",
        timestamp: isoDate(-11 * DAY)
      },
      {
        id: "kb-txn-007",
        accountId: "kb-checking",
        amount: 1_850.00,
        currencyCode: "CZK",
        description: "Vodafone - měsíční tarif",
        merchantName: "Vodafone",
        timestamp: isoDate(-13 * DAY)
      },
      {
        id: "kb-txn-008",
        accountId: "kb-checking",
        amount: 299.00,
        currencyCode: "CZK",
        description: "HBO Max předplatné",
        merchantName: "HBO Max",
        timestamp: isoDate(-15 * DAY)
      },
      {
        id: "kb-txn-009",
        accountId: "kb-checking",
        amount: 125.00,
        currencyCode: "CZK",
        description: "Bolt - jízda Letná",
        merchantName: "Bolt",
        timestamp: isoDate(-19 * DAY)
      },
      {
        id: "kb-txn-010",
        accountId: "kb-checking",
        amount: 780.00,
        currencyCode: "CZK",
        description: "Lidl - víkendový nákup",
        merchantName: "Lidl",
        timestamp: isoDate(-22 * DAY)
      }
    ]
  }
};
