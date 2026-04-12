import SwiftUI

struct OnboardingView: View {
    @Binding var settings: ConnectionSettings
    var onComplete: () -> Void

    @State private var step: Step = .welcome
    @State private var plaidLinkController: PlaidLinkController?
    @State private var isConnecting = false
    @State private var errorMessage: String?

    private enum Step {
        case welcome
        case connect
    }

    var body: some View {
        VStack(spacing: 0) {
            Spacer()
            branding
            Spacer()
            currentStep
            Spacer().frame(height: 40)
        }
        .padding(.horizontal, AppTheme.outerPadding)
        .background(AppTheme.dashboardBackground.ignoresSafeArea())
        .alert("Connection Error", isPresented: showingError) {
            Button("OK", role: .cancel) { errorMessage = nil }
        } message: {
            Text(errorMessage ?? "")
        }
        .background {
            if let handler = plaidLinkController?.handler {
                Color.clear
                    .plaidLink(isPresented: plaidLinkPresented, handler: handler)
            }
        }
    }

    private var branding: some View {
        VStack(spacing: 16) {
            PhosphorIcon.CreditCard()
                .fill(.primary.opacity(0.8))
                .frame(width: 64, height: 64)

            Text("ExpenseOS")
                .font(.largeTitle.weight(.bold))

            Text("Connect your bank to see real-time\nbalances, spending, and scores.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
    }

    @ViewBuilder
    private var currentStep: some View {
        switch step {
        case .welcome:
            welcomeStep
        case .connect:
            connectStep
        }
    }

    private var welcomeStep: some View {
        VStack(spacing: 16) {
            VStack(spacing: 12) {
                LabeledContent("Backend URL") {
                    TextField("https://...", text: $settings.apiBaseURL)
                        .textContentType(.URL)
                        .keyboardType(.URL)
                        .autocorrectionDisabled()
                        .textInputAutocapitalization(.never)
                        .multilineTextAlignment(.trailing)
                }

                Divider()

                LabeledContent("User ID") {
                    TextField("demo-user", text: $settings.userID)
                        .autocorrectionDisabled()
                        .textInputAutocapitalization(.never)
                        .multilineTextAlignment(.trailing)
                }
            }
            .padding(AppTheme.cardPadding)
            .background(.regularMaterial, in: RoundedRectangle(cornerRadius: AppTheme.compactCornerRadius))

            Button {
                settings.mode = .live
                step = .connect
            } label: {
                Text("Continue")
                    .font(.headline)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 14)
            }
            .buttonStyle(.borderedProminent)
            .disabled(settings.validationMessage != nil)

            Button("Use Mock Data") {
                settings.mode = .mock
                settings.hasCompletedOnboarding = true
                settings.save()
                onComplete()
            }
            .font(.subheadline)
            .foregroundStyle(.secondary)
        }
    }

    private var connectStep: some View {
        VStack(spacing: 16) {
            Button {
                Task { await connectBank() }
            } label: {
                HStack(spacing: 8) {
                    PhosphorIcon.CreditCard()
                        .fill(.white)
                        .frame(width: 20, height: 20)
                    Text(isConnecting ? "Connecting…" : "Connect Your Bank")
                        .font(.headline)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 14)
            }
            .buttonStyle(.borderedProminent)
            .disabled(isConnecting)

            Button("Back") { step = .welcome }
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
    }

    private var showingError: Binding<Bool> {
        Binding(get: { errorMessage != nil }, set: { if !$0 { errorMessage = nil } })
    }

    private var plaidLinkPresented: Binding<Bool> {
        Binding(
            get: { plaidLinkController?.isShowingLink ?? false },
            set: { plaidLinkController?.isShowingLink = $0 }
        )
    }

    @MainActor
    private func connectBank() async {
        settings.mode = .live
        settings.save()

        guard let configuration = settings.runtimeConfiguration() else {
            errorMessage = "Invalid backend configuration."
            return
        }

        let controller = PlaidLinkController(configuration: configuration)
        plaidLinkController = controller
        isConnecting = true

        await controller.startLink {
            isConnecting = false
            settings.hasCompletedOnboarding = true
            settings.save()
            onComplete()
        }

        // If we get here without onComplete firing, Plaid was dismissed
        if let error = controller.errorMessage {
            errorMessage = error
        }
        isConnecting = false
    }
}
