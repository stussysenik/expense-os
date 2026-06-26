## Context

ExpenseOS is a SwiftUI debt dashboard with a Fastify+TS backend that already integrates Plaid (Link, public-token exchange, `/accounts/balance/get`, `/liabilities/get`, `/item/get`) but stores items in memory and has **no authentication** — `userId` is an unvalidated free-form string passed in the request body (`backend/src/routes/plaid.ts`). The user has decided to adopt **Convex** as the primary backend and to make this the project's first authenticated, multi-tenant, 2FA-protected surface, with the goal of public release. Plaid production access is in review (requested 2026-04-06) with explicit security commitments (AES-256 token encryption at rest, TLS in transit, retention/deletion policy).

The headline product feature is a forward-looking payment plan ("never miss a payment"), built on real spend (Plaid Transactions, not currently pulled) plus existing balances/liabilities.

## Goals / Non-Goals

**Goals:**
- Multi-tenant data isolation: every record and query scoped to an authenticated user; no anonymous data access.
- Email + password first factor and TOTP second factor, both built explicitly (the learning goal), with recovery codes.
- Plaid access tokens never stored in plaintext and never readable by the client; all Plaid calls server-side.
- Centralized, list-based financial views: debt, per-card spend, derived health score, and a forward payment calendar.
- Preserve the existing `ExpenseOSCore` snapshot/projection model so the widget and app keep consuming one shape.

**Non-Goals:**
- Real bureau credit score (FICO) — not available from Plaid and conflicts with current VISION; the in-app score stays an internally derived health metric.
- Investments/Income/Statements Plaid products, Android, and multi-currency beyond USD.
- Realtime collaboration/sharing — single user per account for now.

## Decisions

### D1: Convex as primary backend (over keeping Fastify)
The user chose full Convex adoption. Convex provides typed queries/mutations/actions, a reactive Swift client, and built-in per-document access control. The existing Fastify Plaid client already talks to Plaid via plain `fetch` (not the Node SDK), so it is ported into Convex **default V8 actions** using `fetch` with `PLAID-SECRET` from the Convex env — no `"use node"` runtime required (see D2a). Fastify is retired for production data paths once parity is reached; it may remain temporarily as a local Plaid sandbox harness.

> **Implementation note (Phase 0):** the local Convex backend on Node v26 refuses to deploy `"use node"` actions (its bundled Node-action support tops out at v24). Staying in the V8 runtime sidesteps this entirely and removes a Node-version pin from the dev setup.
- *Alternative considered:* Hybrid (Fastify keeps Plaid, Convex for app/auth). Rejected per user direction and to avoid running/securing two backends and a sync layer.
- *Trade-off honestly noted:* This relocates Plaid access tokens into Convex's cloud, re-opening the storage surface Plaid is reviewing. Mitigated by D2.

### D2: Plaid access-token encryption (envelope encryption, app-controlled key)
Access tokens are encrypted **before** being written to any Convex table. A master key held in a Convex environment variable (not in any table, never sent to clients) wraps a per-item data key; only ciphertext + wrapped key + IV are stored. Decryption happens transiently inside Node actions immediately before a Plaid call. This satisfies "AES-256 encryption for access tokens at rest" even though storage is Convex-managed, because Convex never holds the plaintext or the master key in a queryable row.
- *Alternative considered:* Rely on Convex platform-level at-rest encryption only. Rejected — does not give app-controlled keys and weakens the commitment to Plaid.

### D2a: Encryption on Web Crypto in the V8 runtime (not node:crypto)
The envelope-encryption helper (`convex/lib/encryption.ts`) is implemented on the Web Crypto API (`crypto.subtle`, AES-256-GCM) rather than `node:crypto`. This lets it run in Convex's default V8 runtime — callable from queries/mutations and actions alike — with no `"use node"` directive and no Node-version pin. Web Crypto appends the 16-byte GCM auth tag to each ciphertext, so the stored blob is `{ciphertext, iv, wrappedKey, keyIv}`. Verified in Phase 0: 11 unit tests green and the schema + helper deploy cleanly to the local deployment.
- *Implication for auth (Phase 2):* password hashing cannot use Argon2id (native Node) in the V8 runtime. Either run hashing in a `"use node"` action on a supported Node version, or use PBKDF2 via Web Crypto (OWASP-acceptable at high iteration counts). Decision deferred to the auth phase — captured in Open Questions.

### D3: Auth model — Convex-stored credentials, custom session tokens
Email + password with a memory-hard hash (Argon2id or scrypt). Sessions are opaque random tokens stored hashed in Convex, returned to the iOS client, kept in the iOS Keychain, and sent as a bearer credential. Password reset via emailed single-use token.
- *Alternative considered:* Convex Auth turnkey provider. Usable, but building the credential/session flow directly serves the stated learning goal and keeps the TOTP integration point explicit. We will evaluate Convex Auth's password provider as the base if it cleanly exposes a 2FA hook.

### D4: TOTP second factor (RFC 6238) + recovery codes
On enrollment: generate a random secret, present it as an `otpauth://` URI + QR for an authenticator app, and require one valid 6-digit code to confirm before marking 2FA active. The secret is stored encrypted (same envelope scheme as D2). At sign-in, after the password passes, require a TOTP code (±1 time-step window). Generate 8–10 single-use recovery codes at enrollment, stored only as hashes. Sessions carry an `aal` (assurance level) so data routes require a 2FA-completed session once 2FA is enabled.
- *Alternative considered:* SMS OTP. Rejected — SIM-swap risk, cost, and weaker than app TOTP for a finance app.

### D5: iOS data layer — Convex Swift client over the snapshot shape
The app subscribes to Convex queries via the Convex Swift client; results are mapped into the existing `ExpenseOSCore` snapshot/projection types so `DashboardView` and the widget are minimally disturbed. `BackendDebtSummaryService` is superseded by a `ConvexDebtSummaryService` conforming to the same `DebtSummaryServicing` protocol. Auth/2FA are new SwiftUI flows gating the dashboard. Tokens live in Keychain (not the leaky `SharedSnapshotStore` / app-group path noted in memory).
- *Alternative considered:* REST-over-HTTP from Convex HTTP actions. Kept as a cheap fallback if the Swift client's maturity is insufficient; validated in Phase 0.
- *Open-source mitigation:* the Convex Swift client is open-source, so a rough edge is fork-and-patched in our own copy rather than blocking on upstream. This de-risks the spike to "works or we patch it." This patch-it-ourselves posture applies to the architecture/client layer only — NOT to auth/2FA/crypto (D2–D4), which stay conservative-up-front with vetted libraries since a flaw there is a silent production hole, not a visible bug.

> **Phase 0 spike result (task 1.3/1.4 — RESOLVED): use the Swift client.** Added `ConvexMobile` 0.8.1 (`get-convex/convex-swift`, exact version) to the `ExpenseOS` app target via XcodeGen `packages`. A launch-arg-gated `ConvexSpikeView` subscribes to a read-only `dashboard:snapshot` query and renders a live, ordered-by-balance debt snapshot over seeded dummy accounts. Verified end-to-end on the iPhone 17 Pro Max simulator (flowdeck build + run): values render reactively and match the backend exactly ($9,863.60 total; $180/$3,330.20 due 7d/30d; next due Jun 20; 4 cards). No HTTP-action fallback needed.
> - **ATS is a non-issue.** The client ships as a Rust/UniFFI binary `xcframework` with its own networking stack, so iOS App Transport Security does not apply — the simulator reached cleartext `http://127.0.0.1:3210` with **no** `NSAllowsLocalNetworking`/`NSAllowsArbitraryLoads` exception. (The prior session's "needs local-http ATS handling" assumption was wrong; recorded here so we don't add a needless exception.)
> - **Decoding note.** Convex `v.number()` is float64 on the wire, so the Swift `Decodable` models use `Double` for all numerics (counts included, cast at the view layer) — avoids the `@ConvexInt` wrapper.
> - **Concurrency note.** The subscription is driven via the publisher's `.values` async sequence iterated inside a `@MainActor` model method (called from `.task`), which keeps reactive updates main-actor-isolated under Swift 6 strict concurrency without Combine-sink isolation workarounds.
> - **Unrelated fix surfaced by the visual check:** the app target lacked a launch screen, so iOS ran it letterboxed at 320×480 pt. Added `INFOPLIST_KEY_UILaunchScreen_Generation: YES`; it now renders edge-to-edge at native resolution (benefits the real dashboard too).

### D6: Spend aggregation + derived score as server-computed projections
`/transactions/sync` cursors per item; transactions stored per user (24-month retention). Spend is aggregated server-side (per card, per statement period / calendar period) so the client renders lists without heavy computation. The derived financial-health score reuses the existing `ScoreFactory` logic, recomputed server-side from real data.

### D7: Payment plan as a forward projection
From each card's statement balance, minimum due, and due date, build a forward-ordered list of upcoming obligations. "Ahead of schedule" = surfacing items before their due date with lead time, plus a single "next payment" focal item consistent with the one-big-number ethos. Pure projection of synced data — no scheduling/payment execution in this change.

## Risks / Trade-offs

- **Plaid tokens in third-party cloud** → D2 envelope encryption with app-controlled master key; never store or log plaintext; decrypt only transiently in Node actions.
- **Convex Swift client maturity unknown** → Phase 0 spike validates reactive auth'd queries from Swift before committing; HTTP-action fallback (D5) if needed.
- **Rolling your own auth/2FA is high-stakes** → use vetted libraries for hashing (Argon2id) and TOTP (a maintained RFC 6238 lib), constant-time comparisons, rate-limit sign-in and TOTP attempts, lock out after N failures; never hand-roll crypto primitives.
- **BREAKING removal of anonymous access** → no real users yet (sandbox only), so migration risk is low; gate all existing data routes behind auth in one cut.
- **Scope is large for one change** → tasks.md is phased (0 spike → auth → 2FA → backend/Plaid port → spend → payment plan → iOS); phases can ship as sequential applies.

## Migration Plan

1. **Phase 0 spike:** stand up Convex, prove an authenticated reactive query reaching the iOS Swift client; decide Swift-client vs HTTP-action.
2. **Auth + 2FA** in Convex with iOS flows; no Plaid yet.
3. **Port Plaid** Link/exchange/balance/liabilities into Convex Node actions with D2 encryption; reach parity with current Fastify behavior; switch iOS connect flow to Convex.
4. **Transactions + spend + score**, then **payment plan**.
5. **Retire Fastify** production paths once parity verified; keep only as optional local sandbox harness.
- *Rollback:* until Phase 5, the Fastify backend remains functional; the iOS app can point back at it via `AppConfig` if a phase regresses.

## Open Questions

- ~~Swift client vs HTTP-action data path (D5) — validate in Phase 0.~~ **RESOLVED: Swift client** (see Phase 0 spike result under D5).
- Convex Auth password provider vs. fully custom (D3) — resolve during Phase 0 based on whether it exposes a clean 2FA gate.
- ~~Password hashing in V8: Argon2id via a `"use node"` action (needs Node ≤24) vs. PBKDF2 via Web Crypto (stays in V8).~~ **RESOLVED (Phase 2): PBKDF2-HMAC-SHA256 via Web Crypto, 600k iterations** (`convex/lib/password.ts`). Keeps the whole auth path in the V8 runtime (the local Node v26 backend refuses to deploy `"use node"` actions); the iteration count is encoded in the stored `pbkdf2$<iters>$<salt>$<hash>` string so it can be raised, and Argon2id can be revisited once we move off the local backend. 23 Vitest unit tests green; full sign-up/sign-in/me/snapshot/sign-out flow verified via `convex run` and on-simulator.
- ~~Email delivery provider for verification/reset/recovery (e.g., Resend/Postmark) — pick in Auth phase.~~ **RESOLVED (Phase 2): provider-agnostic `convex/lib/email.ts`.** Resend HTTP API when `RESEND_API_KEY` is set (works in the V8 runtime via `fetch`, no `"use node"`); with no key the message is logged to the Convex console (dev fallback) so the full token flow runs locally without a credential. Tokens are single-use + time-limited (`authTokens` table, hash-only): 1h reset / 24h verify. Swap providers by changing only `sendEmail`. Email verification is non-blocking (it doesn't gate the dashboard — assurance level still does).
- Where the envelope master key lives long-term (Convex env var now; KMS later?) before full production.
