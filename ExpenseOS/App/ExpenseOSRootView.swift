import SwiftUI
import ExpenseOSCore

struct ExpenseOSRootView: View {
    @State private var connectionSettings = ExpenseOSRootView.bootstrapSettings
    @State private var dashboardModel = ExpenseOSRootView.makeDashboardModel(settings: ExpenseOSRootView.bootstrapSettings)
    @State private var plaidLinkController = ExpenseOSRootView.makePlaidLinkController(settings: ExpenseOSRootView.bootstrapSettings)
    @State private var spendDashboardModel: SpendDashboardModel?
    @State private var draftSettings = ExpenseOSRootView.bootstrapSettings
    @State private var isShowingSettings = false

    var body: some View {
        if connectionSettings.hasCompletedOnboarding {
            dashboard
        } else {
            OnboardingView(settings: $connectionSettings) {
                rebuildServices()
            }
        }
    }

    @ViewBuilder
    private var dashboard: some View {
        Group {
            switch connectionSettings.ledgerMode {
            case .credit:
                DashboardView(
                    model: dashboardModel,
                    plaidLinkController: plaidLinkController,
                    onOpenSettings: openSettings,
                    onConnectionConfigured: handleConnectionConfigured
                )
            case .debit:
                if let spendModel = spendDashboardModel {
                    SpendDashboardView(
                        model: spendModel,
                        onOpenSettings: openSettings
                    )
                } else {
                    ProgressView("Loading...")
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
        }
        .onAppear {
            AppTheme.activeTheme = connectionSettings.theme
            ensureSpendModelIfNeeded()
        }
        .sheet(isPresented: $isShowingSettings) {
            ConnectionSettingsView(
                settings: $draftSettings,
                validationMessage: draftSettings.validationMessage,
                onCancel: closeSettings,
                onSave: saveSettings
            )
        }
    }

    private func rebuildServices() {
        AppTheme.activeTheme = connectionSettings.theme
        dashboardModel.stop()
        dashboardModel = Self.makeDashboardModel(settings: connectionSettings)
        dashboardModel.start()
        plaidLinkController = Self.makePlaidLinkController(settings: connectionSettings)

        if connectionSettings.ledgerMode == .debit {
            spendDashboardModel?.stop()
            spendDashboardModel = Self.makeSpendDashboardModel(settings: connectionSettings)
            spendDashboardModel?.start()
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
        rebuildServices()
        isShowingSettings = false
    }

    private func handleConnectionConfigured(_ settings: ConnectionSettings) {
        connectionSettings = settings
        rebuildServices()
        // After rebuilding, plaidLinkController now has a valid configuration.
        // Start Plaid Link automatically so the user lands directly in the link flow.
        Task {
            await plaidLinkController.startLink {
                await dashboardModel.refresh()
            }
        }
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

    private func ensureSpendModelIfNeeded() {
        guard connectionSettings.ledgerMode == .debit, spendDashboardModel == nil else { return }
        spendDashboardModel = Self.makeSpendDashboardModel(settings: connectionSettings)
    }

    private static func makeSpendDashboardModel(settings: ConnectionSettings) -> SpendDashboardModel {
        let service: any SpendSummaryServicing
        if let configuration = settings.runtimeConfiguration() {
            service = BackendSpendSummaryService(configuration: configuration)
        } else {
            service = MockSpendSummaryService()
        }
        return SpendDashboardModel(service: service)
    }
}
