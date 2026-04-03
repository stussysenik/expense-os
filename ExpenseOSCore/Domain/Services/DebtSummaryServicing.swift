import Foundation

public protocol DebtSummaryServicing: Sendable {
    func streamSummary() -> AsyncThrowingStream<DebtSnapshot, Error>
    func refreshSummary(forceRealtime: Bool) async throws -> DebtSnapshot
}
