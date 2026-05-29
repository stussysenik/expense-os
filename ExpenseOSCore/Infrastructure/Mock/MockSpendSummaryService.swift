import Foundation

public struct MockSpendSummaryService: SpendSummaryServicing {
    public init() {}

    public func streamSummary() -> AsyncThrowingStream<SpendSnapshot, Error> {
        AsyncThrowingStream { continuation in
            let task = Task {
                do {
                    let snapshot = MockSpendScenario.previewSnapshot()
                    continuation.yield(snapshot)

                    while !Task.isCancelled {
                        try await Task.sleep(nanoseconds: 60_000_000_000)
                        continuation.yield(snapshot)
                    }

                    continuation.finish()
                } catch is CancellationError {
                    continuation.finish()
                } catch {
                    continuation.finish(throwing: error)
                }
            }

            continuation.onTermination = { _ in
                task.cancel()
            }
        }
    }

    public func refreshSummary(forceRealtime: Bool) async throws -> SpendSnapshot {
        MockSpendScenario.previewSnapshot()
    }
}
