# Roadmap

## Table of Contents

- [Now](#now)
- [Next](#next)
- [Later](#later)

## Now — Plaid Production Migration (blocked on Plaid approval)

Submitted 2026-04-06. Waiting for:
- **Limited Production keys** — free tier, real bank connections (non-OAuth institutions)
- **Full Production access** — Pay-as-you-go plan, OAuth institutions (Chase, BofA, Wells Fargo)
- **Security questionnaire reviewed** — MFA docs, data retention policy, encryption-at-rest commitments submitted

### Ready to build once keys arrive

- Encrypt Plaid access tokens at rest (AES-256) — committed in security questionnaire
- Implement real webhook handler (currently a stub that echoes type)
- Wire `PLAID_ENV=production` with production credentials
- Remove legacy `development` environment URL
- Set up OAuth redirect flow with Universal Links (for major banks)
- Add `/item/remove` endpoint for user-initiated disconnection
- Implement data retention/disposal per submitted policy (24-month tx, 30-day grace)

## Next

- Finish OAuth-grade native Plaid Link support with associated domains and Apple App Site Association file
- Host OAuth redirect page on HTTPS domain
- Add Transactions webhook processing (`SYNC_UPDATES_AVAILABLE`, `DEFAULT_UPDATE`, `HISTORICAL_UPDATE`)
- Add reliable native UI smoke coverage for both mock and backend modes
- Implement user consent and privacy policy screens

## Later

- Expand to Investments, Income, and Statements products (access already requested)
- Add Enrich for better transaction categorization and merchant logos
- Add Recurring Transactions detection for subscription tracking
- Expand issuer coverage and data freshness reporting
- Add more exact payment projections and risk signals
- Support additional regional banking systems only if the unified ledger stays coherent
