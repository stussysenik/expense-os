import SwiftUI
import ExpenseOSCore

/// Root of the authenticated Convex experience (gated behind `-ExpenseOSConvexSpike`).
/// Owns the auth model and routes: loading → sign-in → live dashboard with a
/// settings sheet. The session token from auth is the bearer credential the
/// dashboard query is scoped by.
struct ConvexExperienceView: View {
    @State private var model: ConvexAuthModel
    @State private var isShowingSettings = false

    init(deploymentURL: String = AppConfig.convexDeploymentURL()) {
        _model = State(wrappedValue: ConvexAuthModel(deploymentURL: deploymentURL))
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
            case .signedIn(let email, let token):
                ConvexSpikeView(
                    client: model.client,
                    token: token,
                    onOpenSettings: { isShowingSettings = true }
                )
                .sheet(isPresented: $isShowingSettings) {
                    SettingsView(
                        email: email,
                        deploymentURL: model.deploymentURL,
                        client: model.client,
                        token: token,
                        onSignOut: {
                            isShowingSettings = false
                            Task { await model.signOut() }
                        },
                        onClose: { isShowingSettings = false }
                    )
                }
            }
        }
        .task {
            await model.bootstrap()
        }
    }
}
