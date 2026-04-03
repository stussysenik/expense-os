import SwiftUI
import ExpenseOSCore

struct ExpenseOSRootView: View {
    @State private var connectionSettings = ExpenseOSRootView.bootstrapSettings
    @State private var dashboardModel = ExpenseOSRootView.makeDashboardModel(settings: ExpenseOSRootView.bootstrapSettings)
    @State private var plaidLinkController = ExpenseOSRootView.makePlaidLinkController(settings: ExpenseOSRootView.bootstrapSettings)
    @State private var draftSettings = ExpenseOSRootView.bootstrapSettings
    @State private var isShowingSettings = false

    var body: some View {
        DashboardView(
            model: dashboardModel,
            plaidLinkController: plaidLinkController,
            onOpenSettings: openSettings
        )
        .sheet(isPresented: $isShowingSettings) {
            ConnectionSettingsView(
                settings: $draftSettings,
                validationMessage: draftSettings.validationMessage,
                onCancel: closeSettings,
                onSave: saveSettings
            )
        }
    }

    private func openSettings() {
        draftSettings = connectionSettings
        isShowingSettings = true
    }

    private func closeSettings() {
        isShowingSettings = false
    }

    private func saveSettings() {
        guard draftSettings.validationMessage == nil else {
            return
        }

        connectionSettings = draftSettings
        connectionSettings.save()

        dashboardModel.stop()
        dashboardModel = Self.makeDashboardModel(settings: connectionSettings)
        dashboardModel.start()
        plaidLinkController = Self.makePlaidLinkController(settings: connectionSettings)

        isShowingSettings = false
    }

    private static let bootstrapSettings = ConnectionSettings.load()

    private static func makeDashboardModel(settings: ConnectionSettings) -> DashboardModel {
        let service: any DebtSummaryServicing
        if let configuration = settings.runtimeConfiguration() {
            service = BackendDebtSummaryService(configuration: configuration)
        } else {
            service = MockDebtSummaryService()
        }

        return DashboardModel(
            service: service,
            snapshotStore: SharedSnapshotStore()
        )
    }

    private static func makePlaidLinkController(settings: ConnectionSettings) -> PlaidLinkController {
        PlaidLinkController(configuration: settings.runtimeConfiguration())
    }
}
