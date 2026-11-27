# ExpenseOS

Credit-card debt collapses into one current number on a SwiftUI dashboard.

**Reviewed 2026-11-27** · 2026-04-03 → 2026-07-07 · 7 commits

- **What it is** — iPhone dashboard and WidgetKit snapshot backed by Appwrite Functions and Plaid liabilities
- **Focus** — knowing what is owed now, what lands in 7 or 30 days, and how stale the figures are
- **Learning outcome** — wiring native auth, TOTP recovery, and a server-side debt rollup into one screen
- **Innovation** — a derived Debt Pressure score is computed in Appwrite, so the phone renders a snapshot instead of raw bank data
- **Build** — 95 days, 7 commits

## Screenshots / evidence

![ExpenseOS dashboard captured by the Maestro smoke run](<./artifacts/maestro/2026-06-26_183719/screenshot-❌-1782491883196-(smoke).png>)

Capture from the 2026-06-26 smoke run; the filename records that run's failure state.

## Run

```sh
xcodegen generate
flowdeck build --scheme ExpenseOS --simulator "iPhone 17 Pro Max"
flowdeck run   --scheme ExpenseOS --simulator "iPhone 17 Pro Max"
brew install appwrite-cli && appwrite login   # one time
./scripts/deploy-appwrite.sh                   # push from appwrite.json + set variables
pnpm test                                      # compute-dashboard rollup tests
```

## Details

- `compute-dashboard` is the one rollup; incremental sync, signed webhooks, and the forward payment plan stayed on the retired Convex backend
- Without linked Plaid accounts the surface paints a deterministic mock snapshot
