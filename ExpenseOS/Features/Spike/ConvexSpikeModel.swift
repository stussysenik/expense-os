import Combine
import ConvexMobile
import Foundation
import Observation

/// One credit-card line from the `dashboard:snapshot` Convex query.
/// All numerics are `Double` because Convex `v.number()` is a float64 over the wire.
struct ConvexCard: Decodable, Identifiable, Equatable {
    let id: String
    let name: String
    let kind: String
    let currentBalance: Double
    let statementBalance: Double?
    let minimumDue: Double?
    let dueDate: String?
    let creditLimit: Double?
    let overdue: Bool
    let spendMonthToDate: Double
    let spendStatementToDate: Double

    var utilization: Double? {
        guard let creditLimit, creditLimit > 0 else { return nil }
        return currentBalance / creditLimit
    }
}

/// Aggregate spend windows across all cards (payments/transfers excluded server-side).
struct ConvexSpend: Decodable, Equatable {
    let monthToDate: Double
    let statementToDate: Double
}

/// One weighted input to the derived score.
struct ConvexScoreComponent: Decodable, Equatable, Identifiable {
    let key: String
    let label: String
    let weight: Double
    let value: Double
    let impact: String

    var id: String { key }
}

/// Derived "Debt Pressure" score — an internal model, explicitly not a bureau score.
struct ConvexScore: Decodable, Equatable {
    let kind: String
    let label: String
    let source: String
    let value: Double
    let scaleMin: Double
    let scaleMax: Double
    let direction: String
    let summary: String
    let components: [ConvexScoreComponent]
}

/// Read-only unified snapshot projected server-side and ordered by importance.
struct ConvexSnapshot: Decodable, Equatable {
    let currencyCode: String
    let totalOwed: Double
    let dueWithin7: Double
    let dueWithin30: Double
    let nextDueDate: String?
    let accountCount: Double
    let spend: ConvexSpend
    let score: ConvexScore
    let cards: [ConvexCard]
}

/// Phase 0 spike model: owns a `ConvexClient` and surfaces the live `dashboard:snapshot`
/// subscription as observable state. Read-only — no mutations from the client. We drive
/// the subscription through its `.values` async sequence so the reactive updates land on
/// the main actor without tripping Swift 6 strict-concurrency sink isolation.
@MainActor
@Observable
final class ConvexSpikeModel {
    enum State: Equatable {
        case connecting
        case loaded(ConvexSnapshot)
        /// Terminal: the retry budget was exhausted. `attempt` is how many
        /// consecutive failures we tolerated before giving up (shown to the user).
        case failed(message: String, attempt: Int)
    }

    private(set) var state: State = .connecting
    /// True once a snapshot has rendered at least once. While true, reconnect
    /// attempts stay silent — we keep the last good data on screen instead of
    /// flashing the skeleton — which is the durable-execution stance: a transient
    /// gap is not a user-visible failure.
    private(set) var hasLoaded = false

    private let client: ConvexClient
    private let token: String
    private let retryPolicy: RetryPolicy
    private var isObserving = false

    init(client: ConvexClient, token: String, retryPolicy: RetryPolicy = .default) {
        self.client = client
        self.token = token
        self.retryPolicy = retryPolicy
    }

    /// Durable subscription loop. A healthy stream resets the backoff budget; a
    /// transient error (or an unexpected stream close) backs off with jittered
    /// exponential delay and re-subscribes, leaving the last snapshot visible.
    /// Only after `maxAttempts` consecutive failures do we surface a terminal
    /// `.failed`, recoverable via `retry()`. Reentrancy-guarded so the view's
    /// `.task` and a manual retry can't run two loops at once.
    func observe() async {
        guard !isObserving else { return }
        isObserving = true
        defer { isObserving = false }

        if case .failed = state {
            state = hasLoaded ? state : .connecting
        }
        if !hasLoaded { DiagnosticsCenter.shared.report(convexState: .connecting) }

        var attempt = 0
        while !Task.isCancelled {
            var errored = false
            do {
                let values = client
                    .subscribe(to: "dashboard:snapshot", with: ["token": token], yielding: ConvexSnapshot.self)
                    .values
                for try await snapshot in values {
                    attempt = 0 // healthy data resets the backoff budget
                    hasLoaded = true
                    state = .loaded(snapshot)
                    DiagnosticsCenter.shared.reportSnapshot()
                }
            } catch is CancellationError {
                return
            } catch {
                errored = true
                attempt += 1
                let message = Self.message(from: error)
                guard attempt <= retryPolicy.maxAttempts else {
                    state = .failed(message: message, attempt: attempt)
                    DiagnosticsCenter.shared.reportConvexFailure(message, attempt: attempt, terminal: true)
                    return
                }
                DiagnosticsCenter.shared.reportConvexFailure(message, attempt: attempt, terminal: false)
                if !hasLoaded { state = .connecting }
            }

            if Task.isCancelled { return }

            // A normal close (no error) also backs off, so a flapping stream can't
            // hot-loop re-subscriptions.
            if !errored {
                attempt += 1
                if attempt > retryPolicy.maxAttempts { return }
            }
            try? await Task.sleep(for: retryPolicy.delay(forAttempt: attempt))
        }
    }

    /// Re-enter the durable loop after a terminal failure.
    func retry() async {
        await observe()
    }

    /// Prefer the server-provided `ConvexError` message over a raw transport error.
    private static func message(from error: Error) -> String {
        if case let ClientError.ConvexError(data) = error {
            let trimmed = data.trimmingCharacters(in: CharacterSet(charactersIn: "\""))
            if !trimmed.isEmpty { return trimmed }
        }
        return "Couldn't reach the server. Check your connection and try again."
    }
}
