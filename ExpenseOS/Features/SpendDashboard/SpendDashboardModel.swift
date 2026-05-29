import Foundation
import Observation
import ExpenseOSCore

@MainActor
@Observable
final class SpendDashboardModel {
    var snapshot: SpendSnapshot?
    var errorMessage: String?
    var isRefreshing = false

    private let service: any SpendSummaryServicing
    private var streamTask: Task<Void, Never>?

    init(service: any SpendSummaryServicing) {
        self.service = service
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
            errorMessage = "Refresh failed. Showing the last data."
        }

        isRefreshing = false
    }

    func stop() {
        streamTask?.cancel()
        streamTask = nil
    }

    private func apply(_ snapshot: SpendSnapshot) {
        self.snapshot = snapshot
        errorMessage = nil
    }

    private func setError(_ message: String) {
        errorMessage = message
    }
}
