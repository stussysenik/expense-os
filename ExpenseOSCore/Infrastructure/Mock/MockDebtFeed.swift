import Foundation

public actor MockDebtFeed {
    public static let shared = MockDebtFeed()

    private var currentSnapshot = MockDebtScenario.snapshot(step: 0, generatedAt: .now)
    private var continuations: [UUID: AsyncThrowingStream<DebtSnapshot, Error>.Continuation] = [:]
    private var heartbeatTask: Task<Void, Never>?
    private var step = 0

    public func stream() -> AsyncThrowingStream<DebtSnapshot, Error> {
        AsyncThrowingStream { continuation in
            let identifier = UUID()
            continuations[identifier] = continuation
            continuation.yield(currentSnapshot)
            startHeartbeatIfNeeded()

            continuation.onTermination = { _ in
                Task {
                    await self.removeContinuation(identifier)
                }
            }
        }
    }

    public func refresh(forceRealtime: Bool) -> DebtSnapshot {
        step += 1
        currentSnapshot = MockDebtScenario.snapshot(step: step + (forceRealtime ? 2 : 0), generatedAt: .now)
        broadcast(currentSnapshot)
        return currentSnapshot
    }

    private func startHeartbeatIfNeeded() {
        guard heartbeatTask == nil else {
            return
        }

        heartbeatTask = Task {
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(18))
                _ = refresh(forceRealtime: false)
            }
        }
    }

    private func removeContinuation(_ identifier: UUID) {
        continuations.removeValue(forKey: identifier)

        if continuations.isEmpty {
            heartbeatTask?.cancel()
            heartbeatTask = nil
        }
    }

    private func broadcast(_ snapshot: DebtSnapshot) {
        for continuation in continuations.values {
            continuation.yield(snapshot)
        }
    }
}
