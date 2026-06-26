## Context

The iOS application currently uses native `@Observable` for state management and an in-house Fastify/Node backend for auth and Plaid orchestration. As the application scales to support multiple users and complex ML/AI features (via vector search), this architecture presents significant maintenance overhead and scaling bottlenecks. 

## Goals / Non-Goals

**Goals:**
- Enforce strict Unidirectional Data Flow in iOS using Point-Free's The Composable Architecture (TCA).
- Move all backend and auth infrastructure strictly to Convex, using Clerk/Apple Auth for session management.
- Eliminate the legacy Fastify/Node backend entirely.

**Non-Goals:**
- Re-writing the core UI visual design language (we are only refactoring how state flows beneath it).
- Changing the primary database provider (we are fully committed to Convex).

## Decisions

1. **Adopt TCA (`swift-composable-architecture`)**: Native observation allows views to easily mutate state directly, leading to spaghetti state in complex flows. TCA forces features into explicit `State`, `Action`, and `Reducer` paradigms, making testing deterministic without UI rendering.
2. **Convex Auth over Custom Crypto**: Maintaining a bespoke authentication server (managing PBKDF2 hashes and TOTP) is a security liability. We offload JWT management, sessions, and 2FA to Convex Auth integrated with Clerk.
3. **Delete the Node Backend**: Convex supports serverless edge functions, CRON jobs, and vector embeddings natively. The Node layer is redundant, adds latency, and splits the codebase unnecessarily.

## Risks / Trade-offs

- **[Risk] TCA has a steep learning curve and boilerplate.** → *Mitigation:* We will start by scaffolding TCA purely on the new `AppFeature` and `SignInFeature` to establish clear, readable patterns for the team before migrating complex domain engines.
- **[Risk] Convex vendor lock-in.** → *Mitigation:* This is an accepted trade-off to achieve Staff-level velocity, seamless vector search, and edge scalability without dedicated DevOps engineers.
