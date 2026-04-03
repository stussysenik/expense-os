# ExpenseOS Scoring

## Decision

ExpenseOS should show multiple score families, never one blended mystery score.

Separate them like this:

- `Debt Pressure Score`
- `FICO Score`
- `VantageScore`
- `Cash-Flow Risk`

## Why they must stay separate

These scores are built from different raw materials.

- `Debt Pressure Score` is our internal model. It uses connected balances, due dates, stale connection state, and utilization.
- `FICO Score` is a bureau score family and should only come from a bureau-authorized source.
- `VantageScore` is also a bureau score family, but it is not the same model as FICO even when the scale looks similar.
- `Cash-Flow Risk` is a bank-data score family built from transactions, recurring income, liquidity, and spending volatility.

If you blend them into one “smart” number, the product becomes less precise, not more precise.

## What the user should see

Primary number:

- `Total owed now`

Secondary score cards:

- `Debt Pressure Score`
  - scale `0-100`
  - higher is worse
  - explain the components directly
- `FICO Score`
  - scale usually `300-850`
  - higher is better
  - label source and version when available
- `VantageScore`
  - scale usually `300-850`
  - higher is better
  - label version when available
- `Cash-Flow Risk`
  - provider-defined scale
  - higher/lower direction must be labeled explicitly

## Official model notes

### FICO

According to myFICO, the classic high-level factor mix is:

- Payment history: 35%
- Amounts owed: 30%
- Length of credit history: 15%
- New credit: 10%
- Credit mix: 10%

Important nuance:

- myFICO also says the relative importance can vary by person and score version.
- Different lenders may use different FICO versions, so a user can have multiple valid FICO scores at the same time.

### VantageScore

According to VantageScore’s consumer guidance, the model emphasizes:

- Payment history as extremely influential
- Age and type of credit as highly influential
- Credit utilization as highly influential
- Total balances and debt as moderately influential
- Recent credit behavior and new accounts as less influential or moderately influential depending on guide/version

Important nuance:

- VantageScore 4.0 is a different model family from FICO.
- It should never be labeled as “basically the same as FICO.”

## Product rule

Do not compute or estimate `FICO Score` or `VantageScore` from Plaid balance data.

What we can compute from linked accounts:

- total owed now
- due soon
- utilization-based pressure
- freshness confidence
- later, cash-flow risk from transactions

What requires a different provider:

- real bureau scores
- score version labeling
- bureau reason codes

## Sources

- myFICO overview of score composition: https://www.myfico.com/credit-education/credit-scores/whats-in-your-credit-score
- myFICO payment history explanation: https://www.myfico.com/credit-education/credit-scores/payment-history
- VantageScore consumer explanation: https://www.vantagescore.com/consumers/how-credit-scores-work/
- Plaid liabilities docs: https://plaid.com/docs/api/products/liabilities/
