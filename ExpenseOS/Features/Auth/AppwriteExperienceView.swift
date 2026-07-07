import SwiftUI
import ExpenseOSCore

/// Root of the authenticated Appwrite experience. Owns the auth model and routes:
/// loading → sign-in → awaiting two-factor → signed-in dashboard.
struct AppwriteExperienceView: View {
    @State private var model: AppwriteAuthModel
    @State private var isShowingSettings = false

    init() {
        _model = State(wrappedValue: AppwriteAuthModel())
    }

    var body: some View {
        Group {
            switch model.state {
            case .loading:
                ProgressView()
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(AppTheme.dashboardBackground.ignoresSafeArea())
            case .signedOut:
                AuthView(model: model)
            case .awaitingTwoFactor:
                TwoFactorVerifyView(model: model)
            case .signedIn(let email, _):
                AuthenticatedView(
                    email: email,
                    onSignOut: {
                        Task { await model.signOut() }
                    }
                )
            }
        }
        .task {
            await model.bootstrap()
        }
    }
}

/// Holds the dashboard model and Plaid controller for the signed-in session.
private struct AuthenticatedView: View {
    let email: String
    var onSignOut: () -> Void

    @State private var dashboardModel: DashboardModel?
    @State private var plaidController: AppwritePlaidController?
    @State private var isShowingSettings = false

    var body: some View {
        Group {
            if let dashboardModel, let plaidController {
                DashboardView(
                    model: dashboardModel,
                    plaidLinkController: plaidController,
                    onOpenSettings: { isShowingSettings = true }
                )
                .sheet(isPresented: $isShowingSettings) {
                    SettingsView(
                        email: email,
                        onSignOut: {
                            isShowingSettings = false
                            onSignOut()
                        },
                        onClose: { isShowingSettings = false }
                    )
                }
            } else {
                ProgressView("Loading dashboard…")
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(AppTheme.dashboardBackground.ignoresSafeArea())
                    .task {
                        await setupSession()
                    }
            }
        }
    }

    private func setupSession() async {
        guard let sessionSecret = KeychainSessionStore().read() else { return }

        let functionClient = AppwriteFunctionClient(
            endpoint: AppConfig.appwriteEndpoint,
            projectID: AppConfig.appwriteProjectID,
            sessionSecret: sessionSecret
        )
        let service = AppwriteDebtSummaryService(functionClient: functionClient)
        let snapshotStore = SharedSnapshotStore()
        let model = DashboardModel(service: service, snapshotStore: snapshotStore)
        let plaid = AppwritePlaidController(functionClient: functionClient)

        dashboardModel = model
        plaidController = plaid
    }
}
