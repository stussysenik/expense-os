import SwiftUI
import ExpenseOSCore

/// A sheet that lets users configure their backend connection and immediately
/// trigger a Plaid Link session without going through full onboarding.
///
/// Pre-fills fields from the current `ConnectionSettings` defaults so returning
/// users only need to confirm rather than re-enter everything.
struct QuickConnectSheet: View {
    @State private var apiBaseURL: String
    @State private var userID: String
    @State private var isConnecting = false
    @State private var errorMessage: String?

    var onConfigured: (ConnectionSettings) -> Void
    var onCancel: () -> Void

    init(onConfigured: @escaping (ConnectionSettings) -> Void, onCancel: @escaping () -> Void) {
        let settings = ConnectionSettings.load()
        _apiBaseURL = State(initialValue: settings.apiBaseURL)
        _userID = State(initialValue: settings.userID)
        self.onConfigured = onConfigured
        self.onCancel = onCancel
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 24) {
                // Header
                VStack(spacing: 8) {
                    Text("Connect Your Bank")
                        .font(.title2.weight(.bold))
                    Text("Enter your backend details to link accounts via Plaid.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                }

                // Fields — match OnboardingView welcomeStep style
                VStack(spacing: 12) {
                    LabeledContent("Backend URL") {
                        TextField("https://...", text: $apiBaseURL)
                            .textContentType(.URL)
                            .keyboardType(.URL)
                            .autocorrectionDisabled()
                            .textInputAutocapitalization(.never)
                            .multilineTextAlignment(.trailing)
                    }

                    Divider()

                    LabeledContent("User ID") {
                        TextField("your-user-id", text: $userID)
                            .autocorrectionDisabled()
                            .textInputAutocapitalization(.never)
                            .multilineTextAlignment(.trailing)
                    }
                }
                .padding(AppTheme.cardPadding)
                .background(.regularMaterial, in: RoundedRectangle(cornerRadius: AppTheme.compactCornerRadius))

                // Connect button
                Button {
                    connect()
                } label: {
                    HStack(spacing: 8) {
                        PhosphorIcon.CreditCard()
                            .fill(.white)
                            .frame(width: 20, height: 20)
                        Text(isConnecting ? "Connecting…" : "Connect")
                            .font(.headline)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 14)
                }
                .buttonStyle(.borderedProminent)
                .disabled(isConnecting || !isValid)

                Spacer()
            }
            .padding(.horizontal, AppTheme.outerPadding)
            .padding(.top, 24)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { onCancel() }
                }
            }
        }
        .alert("Connection Error", isPresented: showingError) {
            Button("OK", role: .cancel) { errorMessage = nil }
        } message: {
            Text(errorMessage ?? "")
        }
    }

    private var isValid: Bool {
        guard let url = URL(string: apiBaseURL.trimmingCharacters(in: .whitespaces)),
              url.scheme != nil,
              !userID.trimmingCharacters(in: .whitespaces).isEmpty else {
            return false
        }
        return true
    }

    private var showingError: Binding<Bool> {
        Binding(
            get: { errorMessage != nil },
            set: { if !$0 { errorMessage = nil } }
        )
    }

    private func connect() {
        var settings = ConnectionSettings.load()
        settings.apiBaseURL = apiBaseURL
        settings.userID = userID
        settings.mode = .live
        settings.save()
        onConfigured(settings)
    }
}
