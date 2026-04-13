# ExpenseOS v2 — Production Sprint Spec

> Staff-level implementation guide. Smallest possible diff. Every line earns its place.

## Objective

Ship three orthogonal upgrades to ExpenseOS in a single branch:

| # | What | Why |
|---|------|-----|
| 1 | **Clerk auth + 2FA** | Replace manual "User ID" TextField with real auth — email/password, TOTP 2FA, session tokens on every API call |
| 2 | **Live Plaid (development env)** | Switch from sandbox fake data to real bank connections; add AES-256 token encryption committed in security questionnaire |
| 3 | **Metal card shaders** | Three photorealistic card renders: Discovery Student (cassette), Amex Blue Cash (electric blue metallic), Bilt 2.0 (brushed graphite iridescent) |

**Target users:** The developer (sole user during development mode). Production users once Plaid full-production approval arrives.

**Non-goals:** App Store submission, OAuth Universal Links, full-production Plaid approval (those are post-spec).

---

## Architecture Diagram

```mermaid
sequenceDiagram
    participant iOS as ExpenseOS iOS
    participant Clerk as Clerk FAPI
    participant Backend as Fastify :3000
    participant Plaid as Plaid API

    iOS->>Clerk: POST /v1/client/sign_in (email+pass)
    Clerk-->>iOS: session token (JWT)
    iOS->>Clerk: POST /v1/client/sign_in/factor_two (TOTP)
    Clerk-->>iOS: session active

    iOS->>Backend: GET /v1/users/:id/snapshot (Bearer JWT)
    Backend->>Clerk: JWKS verify token
    Backend-->>iOS: debt snapshot

    iOS->>Backend: POST /v1/plaid/link-token
    Backend->>Plaid: /link/token/create (development env)
    Plaid-->>Backend: link_token
    Backend-->>iOS: link_token

    iOS->>Plaid: Plaid Link SDK (real bank)
    Plaid-->>iOS: public_token
    iOS->>Backend: POST /v1/plaid/public-token/exchange
    Backend->>Plaid: /item/public_token/exchange
    Plaid-->>Backend: access_token (encrypted AES-256 at rest)
```

---

## 1. Clerk Auth + 2FA

### What changes

**iOS (new file: `ExpenseOS/Features/Auth/ClerkSession.swift`)** — ~80 lines

```
@Observable ClerkSession
  - signIn(email, password) → session token
  - verifyTOTP(code) → session active
  - signOut()
  - var sessionToken: String?        // persisted to Keychain
  - var needsSecondFactor: Bool
```

**iOS — `OnboardingView.swift`**: Replace "User ID" TextField with `ClerkSignInView` (email + password fields + 2FA prompt). Remove manual `userID` from `ConnectionSettings`.

**iOS — `ConnectionSettings.swift`**: Remove `userID` stored string. User ID comes from Clerk session JWT sub claim.

**Backend (new file: `backend/src/middleware/clerkAuth.ts`)** — ~30 lines
- Fetch Clerk JWKS once, cache with 1-hour TTL
- Verify Bearer JWT on protected routes
- Inject `request.userId` from JWT `sub` claim

**Backend — `backend/src/routes/plaid.ts`** + `debt.ts` + `spend.ts`: Add `preHandler: [clerkAuth]` to protected routes.

**Backend — new env vars:**
```
CLERK_PUBLISHABLE_KEY=pk_...
CLERK_SECRET_KEY=sk_...
CLERK_JWKS_URL=https://<your-subdomain>.clerk.accounts.dev/.well-known/jwks.json
```

### Acceptance criteria
- [ ] User can sign in with email + password on iOS
- [ ] 2FA TOTP prompt appears after password (Clerk handles enrollment via dashboard)
- [ ] Session token in Keychain survives app restart
- [ ] Backend rejects requests missing/invalid Bearer token with 401
- [ ] `userId` derived from JWT — no TextField for it anywhere

### Implementation notes
- Use `URLSession` directly — no Clerk Swift SDK needed. FAPI is REST.
- `ClerkSession` stores token in `SecItemAdd` Keychain (not UserDefaults).
- JWKS verification on backend uses `jose` npm package (already in TS ecosystem).
- 2FA enrollment is done in Clerk dashboard by the developer — app just calls `/factor_two`.

---

## 2. Live Plaid (development environment)

### What changes

**Backend — `backend/src/store/plaidItemStore.ts`**: Encrypt `accessToken` before save, decrypt on read.
- Use Node.js `crypto.createCipheriv('aes-256-gcm', key, iv)` 
- Key from `PLAID_TOKEN_ENCRYPTION_KEY` env (32-byte hex)
- Store as `iv:authTag:ciphertext` in DB column

**Backend — `backend/src/config/env.ts`**: Add `PLAID_TOKEN_ENCRYPTION_KEY` validation.

**Backend — `backend/src/routes/plaid.ts`**: Wire webhook handler to actually call `transactionStore.saveTransactions()` on `sync_transactions` events (currently only logs).

**`.env.local`**: Set `PLAID_ENV=development` + development secret (user provides).

### New env vars
```
PLAID_ENV=development
PLAID_SECRET=<development-secret-from-plaid-dashboard>
PLAID_TOKEN_ENCRYPTION_KEY=<64-char-hex-random>
```

### Acceptance criteria
- [ ] `PLAID_ENV=development` → `HttpPlaidGateway` hits `https://production.plaid.com`
- [ ] Access tokens stored as encrypted blob — plaintext never written to DB
- [ ] Webhook `TRANSACTIONS.*` events trigger `transactionStore.saveTransactions()`
- [ ] `tsc --noEmit` passes, existing 39 unit tests still pass

---

## 3. Metal Card Shaders

### Cards to render

| Card | Key visual | Metal technique |
|------|-----------|-----------------|
| **Discovery Student** | Bright orange + cassette-tape slot cutout, holographic foil band | `cardHolographic` shader — rainbow iridescence via sine wave over UV |
| **Amex Blue Cash** | Deep electric blue + Centurion watermark ghost, edge glow | `cardMetallic` shader — anisotropic highlight streak + alpha watermark |
| **Bilt 2.0** | Dark brushed graphite + Bilt logo iridescence, subtle emboss | `cardBrushed` shader — directional noise highlight + logo UV mask |

### What changes

**New file: `ExpenseOS/App/Shaders/CardMaterial.metal`** — three stitchable shaders
```metal
cardHolographic(position, color, size, time)   // Discovery
cardMetallic(position, color, size, time, tilt) // Amex
cardBrushed(position, color, size, time)         // Bilt
```

**New file: `ExpenseOS/App/Shaders/ShaderLibrary+Card.swift`** — Swift wrapper
```swift
enum CardShaders {
    static func holographic(size: CGSize, time: Float, tilt: SIMD2<Float>) -> Shader
    static func metallic(size: CGSize, time: Float, tilt: SIMD2<Float>) -> Shader
    static func brushed(size: CGSize, time: Float) -> Shader
}
```

**Updated: `ExpenseOSCore/Domain/Models/CardDesign.swift`** — add `ShaderKind` enum
```swift
public enum ShaderKind { case holographic, metallic, brushed, gradient }
public struct CardDesign {
    // ... existing fields
    public let shaderKind: ShaderKind  // new
}
// forIssuer(): discover → .holographic, amex → .metallic, bilt → .brushed
```

**Updated: `ExpenseOS/Features/Dashboard/CardArtView.swift`** — apply shader based on `design.shaderKind`
```swift
// Wraps existing gradient in TimelineView for animated shaders
// Uses .colorEffect(shader) for stitchable Metal shaders
// DeviceMotion for tilt (optional, degrades gracefully if unavailable)
```

### Motion parallax (optional, degrades gracefully)
- `CMMotionManager` in `CardArtView` — pitch/roll → tilt uniform
- Only active when motion is available; falls back to static `tilt: .zero`
- Zero new dependencies

### Acceptance criteria
- [ ] Discovery card shows rainbow holographic band that shifts on device tilt
- [ ] Amex Blue card shows directional metallic highlight streak
- [ ] Bilt card shows brushed-metal directional sheen
- [ ] All shaders run at 60fps on iPhone 15 Pro (no Metal Performance HUD spikes)
- [ ] Graceful fallback to gradient when issuer is not one of the three special cards

---

## Project Structure (changed files only)

```
ExpenseOS/
  Features/
    Auth/
      ClerkSession.swift              [NEW] ~80 lines
      ClerkSignInView.swift           [NEW] ~60 lines
    Onboarding/
      OnboardingView.swift            [EDIT] replace manual userId with Clerk
    Dashboard/
      CardArtView.swift               [EDIT] add shader switch
  App/
    Shaders/
      CardMaterial.metal              [NEW] ~120 lines
      ShaderLibrary+Card.swift        [NEW] ~20 lines
ExpenseOSCore/
  Domain/Models/
    CardDesign.swift                  [EDIT] add ShaderKind
backend/src/
  middleware/
    clerkAuth.ts                      [NEW] ~30 lines
  store/
    plaidItemStore.ts                 [EDIT] encrypt/decrypt tokens
  config/
    env.ts                            [EDIT] add CLERK_* + encryption key
  routes/
    plaid.ts                          [EDIT] wire webhook sync + auth guard
    debt.ts                           [EDIT] add auth guard
    spend.ts                          [EDIT] add auth guard
```

Total estimated new LOC: ~370. Edits: ~80.

---

## Code Style

- **Swift**: Swift 6 strict concurrency. `@Observable` not `ObservableObject`. `async/await` not callbacks. No `DispatchQueue.main.async`.
- **TypeScript**: ESM imports, `zod` for validation, explicit return types on all functions.
- **Metal**: `[[ stitchable ]]` shaders only — no custom render pipelines. Use `colorEffect()` modifier.
- **No new dependencies** on iOS. Backend: add `jose` (JWKS), already standard.

---

## Testing Strategy

| Layer | What | How |
|-------|------|-----|
| Backend unit | Token encryption round-trip | Jest: encrypt → store → decrypt → matches |
| Backend unit | Clerk JWT verification | Jest: mock JWKS, valid + invalid tokens |
| Backend integration | Protected routes reject 401 | Existing Fastify inject pattern |
| iOS visual | Card shaders render | flowdeck simulator screenshot |
| iOS E2E | Sign-in → Plaid link → dashboard | Maestro flow (post-spec) |

---

## Boundaries

**Always do:**
- Encrypt Plaid access tokens before any DB write
- Validate Clerk JWT on every protected route
- Test with `tsc --noEmit` + existing 39 Jest tests before declaring done
- Use `flowdeck` to visually verify card shaders before marking complete

**Ask first:**
- Switching PLAID_ENV to `production` (requires full Plaid production approval)
- OAuth Universal Links setup (needs Apple Developer portal access)
- Pushing Clerk JWKS URL or any keys to remote

**Never do:**
- Store access tokens or session tokens in UserDefaults or plaintext files
- Skip JWT validation on any route that touches user financial data
- Add UIKit / new iOS frameworks beyond CoreMotion for parallax
- Introduce a Clerk native SDK package (FAPI REST is sufficient, zero extra dep)

---

## Open Questions (resolve before starting)

1. **Clerk app**: Is the Clerk application already created at dashboard.clerk.com? Need `CLERK_PUBLISHABLE_KEY` and `CLERK_JWKS_URL`.
2. **Plaid development secret**: Is `PLAID_DEVELOPMENT_SECRET` already in `.env.local`, or does it need to be added from the Plaid dashboard?
3. **Card images**: For the Bilt logo UV mask shader — should the shader procedurally draw the "B" logotype, or is there an asset to reference?
4. **2FA enrollment**: Clerk TOTP requires users to scan a QR code once. Should the app show an in-app enrollment screen, or direct users to Clerk's hosted dashboard for initial setup?
