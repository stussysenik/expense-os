import ConvexMobile
import Observation

/// One upcoming card obligation from the `payments:plan` query.
struct ConvexObligation: Decodable, Identifiable, Equatable {
    let cardId: String
    let cardName: String
    let amountDue: Double
    let dueDate: String
    let status: String // "overdue" | "due_soon" | "upcoming"
    let leadDays: Double

    var id: String { cardId }
}

/// Forward-ordered payment plan: every obligation plus the focal `next` payment.
struct ConvexPaymentPlan: Decodable, Equatable {
    let currencyCode: String
    let obligations: [ConvexObligation]
    let next: ConvexObligation?
}

/// Owns the live `payments:plan` subscription. Same main-actor `.values` pattern as
/// `ConvexSpikeModel` so reactive updates stay main-actor-isolated under Swift 6.
@MainActor
@Observable
final class PaymentPlanModel {
    private(set) var plan: ConvexPaymentPlan?
    private let client: ConvexClient
    private let token: String

    init(client: ConvexClient, token: String) {
        self.client = client
        self.token = token
    }

    func observe() async {
        do {
            let values = client
                .subscribe(to: "payments:plan", with: ["token": token], yielding: ConvexPaymentPlan.self)
                .values
            for try await value in values {
                plan = value
            }
        } catch is CancellationError {
            // Expected on view dismissal.
        } catch {
            // Payment plan is a secondary surface; leave the last value in place on error.
        }
    }
}
