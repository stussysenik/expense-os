import Foundation

public protocol SpendSummaryServicing: Sendable {
    func streamSummary() -> AsyncThrowingStream<SpendSnapshot, Error>
    func refreshSummary(forceRealtime: Bool) async throws -> SpendSnapshot
}
