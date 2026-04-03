import Foundation
import Observation
import ExpenseOSCore

@MainActor
@Observable
final class DashboardModel {
    var snapshot: DebtSnapshot?
    var errorMessage: String?
    var isRefreshing = false

    private let service: any DebtSummaryServicing
    private let snapshotStore: SharedSnapshotStore
    private var streamTask: Task<Void, Never>?

    init(service: any DebtSummaryServicing, snapshotStore: SharedSnapshotStore) {
        self.service = service
        self.snapshotStore = snapshotStore
        self.snapshot = snapshotStore.load()
    }

    func start() {
        guard streamTask == nil else {
            return
        }

        let service = service
        streamTask = Task { [weak self, service] in
            do {
                for try await nextSnapshot in service.streamSummary() {
                    guard !Task.isCancelled else {
                        break
                    }

                    self?.apply(nextSnapshot)
                }
            } catch is CancellationError {
            } catch {
                self?.setError("Live sync paused. Pull to refresh.")
            }
        }
    }

    func refresh() async {
        isRefreshing = true

        do {
            let freshSnapshot = try await service.refreshSummary(forceRealtime: true)
            apply(freshSnapshot)
        } catch {
            errorMessage = "Refresh failed. Showing the last good total."
        }

        isRefreshing = false
    }

    func stop() {
        streamTask?.cancel()
        streamTask = nil
    }

    private func apply(_ snapshot: DebtSnapshot) {
        self.snapshot = snapshot
        errorMessage = nil
        snapshotStore.save(snapshot)
    }

    private func setError(_ message: String) {
        errorMessage = message
    }
}
