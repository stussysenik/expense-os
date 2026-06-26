# Spec: ExpenseOS Full Application Architecture (Staff iOS/UI)

## Phase 1: Specify

### 1. Objective
ExpenseOS is a native iOS finance dashboard focusing on exact debt representation and "silent luxury" UX. The core objective is to ingest complex, messy financial data via Plaid/Convex and project it into a highly performant, deterministic, and easily scannable UI. The user must see exactly what they owe and when it's due, fostering absolute trust.

**Staff-Level Considerations:** 
- The app must handle variable network latency, transient states, and offline capabilities gracefully.
- The UI layer must be completely decoupled from data ingestion, treating views as pure projections of immutable state.
- Focus on micro-interactions, spring-based animations, and fluid transitions that scream "premium."

### 2. Tech Stack
- **UI Framework:** SwiftUI (iOS 17+ target), utilizing `@Observable` macros for fine-grained reactivity.
- **Widgets:** WidgetKit with AppIntents for interactive, glanceable updates.
- **Core Domain:** `ExpenseOSCore` (Swift Package) for pure business logic, debt projection, and data-oriented models.
- **Backend/Network:** Convex Swift client for real-time reactive queries, backed by a TypeScript Convex + Plaid infrastructure.
- **Local State/Caching:** SwiftData (or minimal file-based local store) for offline-first capability, syncing with Convex.

### 3. Commands
```bash
# Build & Test Core Logic (No UI dependencies)
swift test --package-path ExpenseOSCore

# Run iOS Unit & Snapshot Tests
xcodebuild test -workspace ExpenseOS.xcworkspace -scheme ExpenseOS -destination 'platform=iOS Simulator,name=iPhone 15 Pro'

# Run Mobile E2E (Maestro)
maestro test .maestro/flows/

# Backend (Convex + Tests)
npm run dev
npm run test
```

### 4. Project Structure (Domain-Driven)
```text
ExpenseOS/
├── App/                  # App Delegate, Scene Delegate, App Lifecycle, DI Container
├── Features/             # Feature slices (e.g., Dashboard, PlaidLink, Settings)
│   ├── Dashboard/
│   │   ├── Views/        # SwiftUI Views
│   │   ├── ViewModels/   # Intent handlers / State projection
│   │   └── Components/   # Feature-specific UI components
├── CoreUI/               # Shared Design System (Colors, Typography, Atoms, Animations)
├── ExpenseOSCore/        # (Swift Package) Pure Swift domain models, isolated from SwiftUI
│   ├── Models/           # Immutable struct models
│   ├── Engines/          # Debt calculation, financial-health derivation
│   └── Mocks/            # Deterministic mock data for previews and tests
├── Infrastructure/       # Convex client wrappers, Plaid integration, Secure Enclave
└── ExpenseOSWidget/      # WidgetKit extension
```

### 5. Code Style & Architecture
- **Data-Oriented Programming (DOP) & Immutability:** All domain models in `ExpenseOSCore` are pure `struct`s. Logic is built via pure functions operating on these structs.
- **UI = f(State):** Views do not mutate state. They dispatch *Intents* to a state container/store.
- **Observation:** Use `@Observable` for minimal view invalidation. Avoid deep hierarchies of `@EnvironmentObject` by injecting scoped state into features.
- **Design System ("Silent Luxury"):**
  - No generic system colors. Use curated hex tokens defined in `CoreUI`.
  - Use fluid layout and typography that scales beautifully with Dynamic Type.
  - Implement custom spring animations (e.g., `.spring(response: 0.4, dampingFraction: 0.7)`) instead of linear `.easeInOut`.

**Code Snippet Example:**
```swift
// Domain Model (Pure, Immutable)
public struct DebtSnapshot: Sendable, Equatable {
    public let totalOwed: Decimal
    public let cards: [CreditCard]
    public let healthScore: Int
}

// State Container
@Observable
@MainActor
public final class DashboardStore {
    public private(set) var snapshot: ViewState<DebtSnapshot> = .loading
    
    public func fetchSnapshot() async {
        // Interacts with Convex Client, updates state
    }
}

// Pure UI Projection
struct DashboardView: View {
    let store: DashboardStore
    
    var body: some View {
        switch store.snapshot {
        case .loading:
            ProgressSkeletonView()
        case .loaded(let data):
            DebtOverview(snapshot: data)
                .transition(.asymmetric(insertion: .opacity.combined(with: .scale(0.98)), removal: .opacity))
        case .error(let err):
            ErrorRecoveryView(error: err)
        }
    }
}
```

### 6. Testing Strategy
- **Core Domain (Swift Testing):** 100% coverage on `ExpenseOSCore` engines and calculators. They are pure functions and must be rigorously tested for edge cases (e.g., zero balances, missed payments).
- **UI Layer (Snapshot Tests):** Use `swift-snapshot-testing` for `CoreUI` components and feature screens across different Dynamic Type sizes and Dark/Light modes.
- **Integration:** UI Tests bridging mocked Convex endpoints to verify state flow.
- **E2E:** Maestro scripts for the critical path (App Launch -> Plaid Link -> Dashboard Render -> View Card Details).

### 7. Boundaries
- **Always do:** 
  - Ensure 60fps/120fps scrolling by keeping `body` evaluations cheap.
  - Make all views accessible (VoiceOver, Dynamic Type).
  - Use deterministic mock data for SwiftUI Previews.
- **Ask first:** 
  - Adding third-party UI libraries (we prefer in-house `CoreUI` to maintain "silent luxury").
  - Changing the Convex schema or Plaid API versions.
- **Never do:** 
  - Store sensitive auth tokens in `UserDefaults`. Always use the Keychain/Secure Enclave.
  - Perform network requests directly inside a SwiftUI View `.task` without an abstracted service layer.
  - Calculate derived data (like health scores) in the UI layer.

---

## Phase 2: Plan

### System Architecture Breakdown
1. **Data Ingestion (Convex Client):** A reactive layer that subscribes to Convex queries. It translates Convex documents into immutable `ExpenseOSCore` DTOs.
2. **Domain Engine (`ExpenseOSCore`):** Takes raw Plaid/Convex DTOs and computes the `DebtSnapshot`. This includes time-based projections, minimum due rollups, and the health score.
3. **State Management:** Scoped `@Observable` stores that hold the `DebtSnapshot` and handle user intents (e.g., "Refresh", "Disconnect Bank").
4. **Presentation (SwiftUI):** Consumes the State. Driven by a robust `CoreUI` design system.

### Implementation Phases
1. **Foundation & CoreUI:** Establish the Design System tokens, typography, and base layout components.
2. **Domain & Data Mocks:** Build out `ExpenseOSCore` with static mock data to power UI development independently of the backend.
3. **Feature Integration (Dashboard):** Implement the primary dashboard with mocked data, focusing heavily on animations and the "silent luxury" feel.
4. **Backend Hookup:** Connect the Convex Swift client, replacing mock providers with real subscriptions.
5. **Plaid Link Native Flow:** Implement the OAuth/LinkKit flow for connecting institutions.
6. **WidgetKit & Polish:** Build the iOS widget, perform accessibility audits, and refine performance profiles (Instruments).

---

## Phase 3: Tasks

### Milestone 1: Foundation & Design System
- [ ] **Task 1.1:** Initialize `ExpenseOSCore` Swift Package with base models (`DebtSnapshot`, `CreditCard`, `Institution`).
  - *Verify:* `swift test` passes for basic model initializers.
- [ ] **Task 1.2:** Implement `CoreUI` design tokens (Color palette, Typography suite, Spacing).
  - *Verify:* SwiftUI Previews show token scales accurately.
- [ ] **Task 1.3:** Build `CoreUI` atomic components (`CardView`, `StatLabel`, `PrimaryButton`).
  - *Verify:* Snapshot tests pass across Dark/Light mode and accessibility text sizes.

### Milestone 2: Domain Engine
- [ ] **Task 2.1:** Implement `DebtProjectionEngine` in `ExpenseOSCore`.
  - *Verify:* Unit tests validate calculations for complex scenarios (multiple cards, overlapping due dates).
- [ ] **Task 2.2:** Build deterministic mock data providers for Previews.
  - *Verify:* Previews compile without network dependencies.

### Milestone 3: Feature - Dashboard (UI Only)
- [ ] **Task 3.1:** Create `DashboardStore` and wire up mock data injection.
  - *Verify:* View state transitions correctly from `.loading` to `.loaded`.
- [ ] **Task 3.2:** Implement the Main Header (Total Owed & Health Score) with entrance animations.
  - *Verify:* 120fps animation profiling in Instruments.
- [ ] **Task 3.3:** Implement the breakdown list (Cards/Loans) with custom swipe actions.
  - *Verify:* Visual validation and Maestro script for scrolling.

### Milestone 4: Backend & Connectivity
- [ ] **Task 4.1:** Integrate Convex Swift client; map Convex `dashboard:snapshot` to `ExpenseOSCore` models.
  - *Verify:* App correctly displays data fetched from a local Convex dev instance.
- [ ] **Task 4.2:** Implement Secure Enclave / Keychain storage for session tokens.
  - *Verify:* Session persists across app restarts, removed on logout.

### Milestone 5: Native Plaid Link
- [ ] **Task 5.1:** Integrate Plaid LinkKit natively.
  - *Verify:* Link opens correctly using a mock `link_token`.
- [ ] **Task 5.2:** Implement OAuth App Site Association and deep linking.
  - *Verify:* Redirecting from a bank app successfully completes the Plaid handshake via Convex action.

### Milestone 6: Widgets & Polish
- [ ] **Task 6.1:** Build `ExpenseOSWidget` sharing `ExpenseOSCore`.
  - *Verify:* Widget updates reflect the correct `DebtSnapshot`.
- [ ] **Task 6.2:** Conduct Performance & Accessibility Audit.
  - *Verify:* VoiceOver successfully navigates the dashboard; no main-thread hangs detected in Instruments.
