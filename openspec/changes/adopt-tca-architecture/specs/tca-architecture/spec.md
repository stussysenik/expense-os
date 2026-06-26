## ADDED Requirements

### Requirement: Strict Unidirectional Data Flow
The iOS application MUST manage all view states using TCA's `Store`. Views MUST NOT mutate state directly or hold local business logic state.

#### Scenario: User Interaction
- **WHEN** the user interacts with a View (e.g. taps a button)
- **THEN** the View MUST send an explicitly defined `Action` to the `Store`.
- **THEN** the `Reducer` MUST process the `Action` and deterministically mutate the `State`.

### Requirement: Deterministic Side Effects
All asynchronous operations (network calls, timer, Plaid data syncs) MUST be executed through TCA `Effect` constructs and use strictly injected `@Dependency`.

#### Scenario: Fetching Data
- **WHEN** the reducer handles a fetch action
- **THEN** it MUST return an `Effect.run` that awaits the injected network client dependency and feeds a result action back into the system, allowing for exhaustive `TestStore` validation.
