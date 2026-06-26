## 1. Setup & Dependencies

- [ ] 1.1 Verify `swift-composable-architecture` is properly integrated into `ExpenseOS` and `ExpenseOSCore` via XcodeGen.
- [ ] 1.2 Verify Convex Auth and Clerk SDKs are configured in the Convex backend and iOS app.

## 2. Core Architecture Scaffolding

- [ ] 2.1 Implement `AppFeature` TCA Reducer (State, Action, body) to act as the root of the application.
- [ ] 2.2 Implement `SignInFeature` TCA Reducer to handle the Clerk authentication flow.
- [ ] 2.3 Wire `SignInFeature` into `AppFeature` using TCA's presentation or navigation state APIs.

## 3. Backend & Auth Migration

- [ ] 3.1 Migrate Convex backend authentication handlers to use Clerk's identity verification.
- [ ] 3.2 Ensure the iOS `SignInFeature` correctly captures the JWT from the identity provider and passes it to the Convex Swift Client.
- [ ] 3.3 Confirm all legacy custom crypto logic (PBKDF2 hashes, manual TOTP) is completely purged from both iOS and Convex.

## 4. UI Layer Migration

- [ ] 4.1 Refactor the existing `SignInView` to observe `StoreOf<SignInFeature>` rather than a native `@Observable` view model.
- [ ] 4.2 Refactor the root `App` or `ContentView` to instantiate and observe `StoreOf<AppFeature>`.
- [ ] 4.3 Add Snapshot tests for the new UI and Reducer unit tests for `SignInFeature` using TCA's exhaustive `TestStore`.
