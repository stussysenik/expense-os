import Combine
import ConvexMobile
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
        case failed(String)
    }

    private(set) var state: State = .connecting
    private let client: ConvexClient
    private let token: String

    init(client: ConvexClient, token: String) {
        self.client = client
        self.token = token
    }

    /// Subscribes to the live, user-scoped query and applies each new value to
    /// `state`. Returns when the enclosing task is cancelled (view disappears) or
    /// the stream errors.
    func observe() async {
        do {
            let values = client
                .subscribe(to: "dashboard:snapshot", with: ["token": token], yielding: ConvexSnapshot.self)
                .values
            for try await snapshot in values {
                state = .loaded(snapshot)
            }
        } catch is CancellationError {
            // Expected on view dismissal; leave the last value in place.
        } catch {
            state = .failed(String(describing: error))
        }
    }
}
