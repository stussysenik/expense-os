import { Client, Databases, ID } from 'node-appwrite';
import { Configuration, PlaidApi, PlaidEnvironments } from 'plaid';

export default async ({ req, res, log, error }: any) => {
  const userId = req.headers['x-appwrite-user-id'];
  const { publicToken } = req.bodyJson;

  if (!userId || !publicToken) {
    return res.json({ error: 'Missing userId or publicToken' }, 400);
  }

  const client = new Client()
    .setEndpoint(process.env.APPWRITE_ENDPOINT!)
    .setProject(process.env.APPWRITE_PROJECT_ID!)
    .setKey(process.env.APPWRITE_API_KEY!);

  const databases = new Databases(client);
  const databaseId = process.env.APPWRITE_DATABASE_ID!;

  const plaidClient = new PlaidApi(new Configuration({
    basePath: PlaidEnvironments[process.env.PLAID_ENV || 'sandbox'],
    baseOptions: {
      headers: {
        'PLAID-CLIENT-ID': process.env.PLAID_CLIENT_ID!,
        'PLAID-SECRET': process.env.PLAID_SECRET!,
      },
    },
  }));

  try {
    const exchange = await plaidClient.itemPublicTokenExchange({ public_token: publicToken });
    const accessToken = exchange.data.access_token;
    const itemId = exchange.data.item_id;

    await databases.createDocument(databaseId, 'plaid_items', ID.unique(), {
      userId,
      itemId,
      accessToken,
      institutionId: exchange.data.institution_id || '',
      status: 'active',
      createdAt: new Date().toISOString(),
    });

    const accountsResponse = await plaidClient.accountsGet({ access_token: accessToken });

    // Liabilities carry the statement balance, minimum payment, and due date that
    // drive the dashboard's due windows. It can lag right after link, so a failure
    // must not block account persistence — we just store the accounts without it.
    const liabilitiesByAccount = new Map<string, any>();
    try {
      const liabilities = await plaidClient.liabilitiesGet({ access_token: accessToken });
      const groups = liabilities.data.liabilities;
      for (const credit of groups.credit ?? []) {
        if (credit.account_id) liabilitiesByAccount.set(credit.account_id, credit);
      }
      for (const student of groups.student ?? []) {
        if (student.account_id) liabilitiesByAccount.set(student.account_id, student);
      }
    } catch (liabilityError: any) {
      log(`Liabilities unavailable at link time: ${liabilityError.message}`);
    }

    for (const account of accountsResponse.data.accounts) {
      const liability = liabilitiesByAccount.get(account.account_id);
      await databases.createDocument(databaseId, 'accounts', ID.unique(), {
        userId,
        plaidItemId: itemId,
        accountId: account.account_id,
        name: account.name,
        officialName: account.official_name || '',
        type: account.type,
        subtype: account.subtype || '',
        currentBalance: account.balances.current ?? 0,
        availableBalance: account.balances.available,
        currencyCode: account.balances.iso_currency_code || 'USD',
        creditLimit: account.balances.limit,
        lastStatementBalance: liability?.last_statement_balance ?? null,
        minimumPayment: liability?.minimum_payment_amount ?? null,
        nextPaymentDueDate: liability?.next_payment_due_date ?? liability?.next_monthly_payment_due_date ?? null,
        isOverdue: liability?.is_overdue ?? false,
        createdAt: new Date().toISOString(),
      });
    }

    return res.json({ itemId });
  } catch (err: any) {
    error(`Failed to exchange public token: ${err.message}`);
    return res.json({ error: 'Failed to link account' }, 500);
  }
};
