## Why

To support future ML/AI scale and handle multiple users flawlessly, the iOS app requires strict state management and the backend requires a scalable edge infrastructure. The existing `@Observable` pattern in iOS lacks the strict unidirectional data flow needed for complex background syncs and multiple engineers. Additionally, maintaining a custom Fastify/Node server for authentication is a security liability when Convex offers managed edge functions, built-in vector search, and seamless auth integrations.

## What Changes

- Delete the legacy `backend/` Fastify/Node project.
- Transition iOS architecture from native `@Observable` to Point-Free's The Composable Architecture (TCA).
- Delegate authentication to Convex Auth (Clerk/Apple).
- **BREAKING**: Re-scaffold the Xcode project with the `swift-composable-architecture` dependency.

## Capabilities

### New Capabilities
- `tca-architecture`: iOS state management enforcing strict unidirectional data flow, reducers, and explicit dependency injection.
- `convex-auth`: Using Convex Auth for identity and session management, replacing the custom hash-based auth.

### Modified Capabilities
- None

## Impact

- `ExpenseOS` and `ExpenseOSCore` targets now depend on `swift-composable-architecture`.
- All iOS Views will become pure projections of `Store<State, Action>`.
- The Node `backend/` is removed entirely, shifting all backend logic solely to `convex/`.
