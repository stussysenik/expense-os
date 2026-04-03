import Foundation

public struct MockDebtSummaryService: DebtSummaryServicing {
    private let feed: MockDebtFeed

    public init(feed: MockDebtFeed = .shared) {
        self.feed = feed
    }

    public func streamSummary() -> AsyncThrowingStream<DebtSnapshot, Error> {
        AsyncThrowingStream { continuation in
            let task = Task {
                do {
                    let stream = await feed.stream()

                    for try await snapshot in stream {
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

    public func refreshSummary(forceRealtime: Bool) async throws -> DebtSnapshot {
        await feed.refresh(forceRealtime: forceRealtime)
    }
}
