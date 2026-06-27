import ConvexMobile
import SwiftUI

/// Basic account settings reached from the dashboard. Shows the signed-in account,
/// real two-factor-auth management (enroll / disable), the live backend, and sign-out.
struct SettingsView: View {
    let email: String
    let deploymentURL: String
    var onSignOut: () -> Void
    var onClose: () -> Void

    @State private var twoFactor: TwoFactorModel
    @State private var emailVerification: EmailVerificationModel
    @State private var isEnrolling = false
    @State private var verificationCode = ""
    @State private var isShowingPrivacy = false

    private let client: ConvexClient
    private let token: String

    init(
        email: String,
        deploymentURL: String,
        client: ConvexClient,
        token: String,
        onSignOut: @escaping () -> Void,
        onClose: @escaping () -> Void
    ) {
        self.email = email
        self.deploymentURL = deploymentURL
        self.client = client
        self.token = token
        self.onSignOut = onSignOut
        self.onClose = onClose
        _twoFactor = State(wrappedValue: TwoFactorModel(client: client, token: token))
        _emailVerification = State(wrappedValue: EmailVerificationModel(client: client, token: token))
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Account") {
                    LabeledContent("Email", value: email)
                        .accessibilityIdentifier("settings.email")
                    emailVerificationRows
                    if let error = emailVerification.errorMessage {
                        Text(error)
                            .font(.footnote)
                            .foregroundStyle(.red)
                    }
                }
                .accessibilityIdentifier("settings.emailVerification")

                Section("Security") {
                    securityRows
                    if let error = twoFactor.errorMessage {
                        Text(error)
                            .font(.footnote)
                            .foregroundStyle(.red)
                    }
                }
                .accessibilityIdentifier("settings.twofactor")

                Section("Backend") {
                    LabeledContent("Convex") {
                        Text(deploymentURL)
                            .font(.footnote.monospaced())
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                            .truncationMode(.middle)
                    }
                    NavigationLink {
                        DiagnosticsView(client: client, token: token, email: email)
                    } label: {
                        Label("Diagnostics", systemImage: "stethoscope")
                    }
                    .accessibilityIdentifier("settings.diagnostics")
                }

                Section("Privacy") {
                    Button("Privacy & data handling") { isShowingPrivacy = true }
                        .accessibilityIdentifier("settings.privacy")
                }

                Section {
                    Button("Sign out", role: .destructive, action: onSignOut)
                        .frame(maxWidth: .infinity)
                        .accessibilityIdentifier("settings.signout")
                }
            }
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done", action: onClose)
                }
            }
            .sheet(isPresented: $isEnrolling) {
                TwoFactorEnrollView(model: twoFactor) {
                    isEnrolling = false
                }
            }
            .sheet(isPresented: $isShowingPrivacy) {
                PrivacyPolicyView()
            }
            .task { await twoFactor.refreshStatus() }
            .task { await emailVerification.refreshStatus() }
        }
    }

    @ViewBuilder
    private var emailVerificationRows: some View {
        switch emailVerification.isVerified {
        case .some(true):
            HStack {
                Label("Email verified", systemImage: "checkmark.seal.fill")
                Spacer()
                Text("Verified").foregroundStyle(.green)
            }
            .accessibilityIdentifier("settings.email.verified")
        case .some(false):
            if emailVerification.codeSent {
                TextField("Verification code", text: $verificationCode)
                    .textContentType(.oneTimeCode)
                    .autocorrectionDisabled()
                    .textInputAutocapitalization(.never)
                    .font(.body.monospaced())
                    .accessibilityIdentifier("settings.email.code")
                Button("Confirm email") {
                    let code = verificationCode.trimmingCharacters(in: .whitespaces)
                    Task { await emailVerification.verify(code: code) }
                }
                .disabled(emailVerification.isWorking
                    || verificationCode.trimmingCharacters(in: .whitespaces).isEmpty)
                .accessibilityIdentifier("settings.email.confirm")
            } else {
                Button {
                    Task { await emailVerification.requestCode() }
                } label: {
                    HStack {
                        Label("Verify email", systemImage: "envelope.badge")
                        Spacer()
                        if emailVerification.isWorking {
                            ProgressView()
                        } else {
                            Text("Send code").foregroundStyle(.secondary)
                        }
                    }
                }
                .disabled(emailVerification.isWorking)
                .accessibilityIdentifier("settings.email.request")
            }
        case .none:
            EmptyView()
        }
    }

    @ViewBuilder
    private var securityRows: some View {
        if let status = twoFactor.status {
            if status.enabled {
                HStack {
                    Label("Two-factor auth", systemImage: "lock.shield.fill")
                    Spacer()
                    Text("On").foregroundStyle(.green)
                }
                LabeledContent("Recovery codes left", value: "\(status.recoveryCodesRemaining)")
                Button("Turn off two-factor", role: .destructive) {
                    Task { await twoFactor.disable() }
                }
                .disabled(twoFactor.isWorking)
                .accessibilityIdentifier("settings.twofactor.disable")
            } else {
                Button {
                    twoFactor.errorMessage = nil
                    isEnrolling = true
                } label: {
                    HStack {
                        Label("Two-factor auth", systemImage: "lock.shield")
                        Spacer()
                        Text("Set up").foregroundStyle(.secondary)
                    }
                }
                .accessibilityIdentifier("settings.twofactor.enroll")
            }
        } else {
            HStack {
                Label("Two-factor auth", systemImage: "lock.shield")
                Spacer()
                ProgressView()
            }
        }
    }
}
