import { Client, Databases, Query } from 'node-appwrite';
import { computeRollup, RollupAccount } from './rollup.js';

export default async ({ req, res, log, error }: any) => {
  const userId = req.headers['x-appwrite-user-id'];
  if (!userId) {
    return res.json({ error: 'Unauthorized' }, 401);
  }

  const client = new Client()
    .setEndpoint(process.env.APPWRITE_ENDPOINT!)
    .setProject(process.env.APPWRITE_PROJECT_ID!)
    .setKey(process.env.APPWRITE_API_KEY!);

  const databases = new Databases(client);
  const databaseId = process.env.APPWRITE_DATABASE_ID!;

  try {
    const now = new Date();

    const [accountsResponse, itemsResponse] = await Promise.all([
      databases.listDocuments(databaseId, 'accounts', [
        Query.equal('userId', userId),
        Query.limit(100),
      ]),
      databases.listDocuments(databaseId, 'plaid_items', [
        Query.equal('userId', userId),
        Query.limit(100),
      ]),
    ]);

    // Only credit lines and loans are debt; depository balances are not "owed".
    const debtAccounts = accountsResponse.documents.filter(
      (a: any) => a.type === 'credit' || a.type === 'loan'
    );

    const itemsById = new Map<string, any>();
    for (const item of itemsResponse.documents) itemsById.set(item.itemId, item);

    // One institution grouping per linked Plaid item.
    const grouped = new Map<string, any[]>();
    for (const account of debtAccounts) {
      const key = account.plaidItemId ?? 'unknown';
      const list = grouped.get(key) ?? [];
      list.push(account);
      grouped.set(key, list);
    }

    const rollupAccounts: RollupAccount[] = debtAccounts.map((a: any) => ({
      currentBalance: a.currentBalance ?? 0,
      minimumDue: a.minimumPayment ?? null,
      nextPaymentDueDate: a.nextPaymentDueDate ?? null,
      currencyCode: a.currencyCode || 'USD',
    }));

    const rollup = computeRollup(rollupAccounts, now, grouped.size);

    const institutions = [...grouped.entries()].map(([itemId, accounts]) => {
      const item = itemsById.get(itemId);
      return {
        id: item?.institutionId || itemId,
        displayName: item?.institutionName || 'Linked Accounts',
        issuerName: item?.institutionName || 'Plaid',
        provider: 'plaid',
        syncState: 'live',
        lastSuccessfulRefresh: now.toISOString(),
        currencyCode: accounts[0]?.currencyCode || 'USD',
        accounts: accounts.map((a: any) => ({
          id: a.accountId,
          displayName: a.name,
          kind: a.type === 'credit' ? 'credit_card' : 'loan',
          currentBalance: a.currentBalance ?? 0,
          statementBalance: a.lastStatementBalance ?? null,
          minimumDue: a.minimumPayment ?? null,
          dueDate: a.nextPaymentDueDate ?? null,
          creditLimit: a.creditLimit ?? null,
          updatedAt: now.toISOString(),
          currencyCode: a.currencyCode || 'USD',
          overdue: a.isOverdue ?? false,
        })),
      };
    });

    const snapshot = {
      generatedAt: now.toISOString(),
      rollup,
      freshness: {
        status: debtAccounts.length > 0 ? 'live' : 'stale',
        oldestInstitutionSync: null,
        newestInstitutionSync: null,
        institutionsNeedingAttention: 0,
      },
      institutions,
      scores: [buildDebtPressureScore(rollup.totalOwedNow, now)],
    };

    return res.json(snapshot);
  } catch (err: any) {
    error(`Failed to compute dashboard: ${err.message}`);
    return res.json({ error: 'Failed to load dashboard' }, 500);
  }
};

function buildDebtPressureScore(totalOwed: number, now: Date) {
  const value = totalOwed > 0 ? Math.min(100, Math.round((totalOwed / 50000) * 100)) : 0;
  return {
    kind: 'debt_pressure',
    label: 'Debt Pressure',
    source: 'ExpenseOS internal model',
    value,
    status: 'available',
    updatedAt: now.toISOString(),
    scaleMin: 0,
    scaleMax: 100,
    direction: 'higher_is_worse',
    summary: 'Higher means your current debt shape is putting more pressure on the next few weeks.',
    detail: 'This is not a bureau credit score. It is an internal rollup of your linked account balances.',
    differences: [],
    components: [
      { key: 'utilization', label: 'Revolving utilization', weight: 0.4, value: 0, impact: 'neutral', detail: '' },
      { key: 'due_30d', label: 'Due within 30 days', weight: 0.25, value: 0, impact: 'neutral', detail: '' },
      { key: 'sync_attention', label: 'Connection health', weight: 0.2, value: 0, impact: 'positive', detail: '' },
      { key: 'overdue', label: 'Overdue accounts', weight: 0.15, value: 0, impact: 'positive', detail: '' },
    ],
  };
}
