import SwiftUI

/// Sign-in second factor (task 3.7): shown when a password-verified session still
/// needs 2FA. Accepts a 6-digit TOTP code or a recovery code and upgrades the
/// session to aal2 via `ConvexAuthModel.verifyTwoFactor`.
struct TwoFactorVerifyView: View {
    @Bindable var model: ConvexAuthModel

    @State private var code = ""
    @FocusState private var focused: Bool

    private var trimmedCode: String { code.trimmingCharacters(in: .whitespaces) }

    var body: some View {
        VStack(spacing: 28) {
            Spacer()

            VStack(spacing: 10) {
                Image(systemName: "lock.shield")
                    .font(.system(size: 44, weight: .semibold))
                    .foregroundStyle(.tint)
                Text("Two-factor verification")
                    .font(.title2.weight(.semibold))
                Text("Enter the 6-digit code from your authenticator app, or one of your recovery codes.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }

            VStack(spacing: 14) {
                TextField("123 456", text: $code)
                    .textContentType(.oneTimeCode)
                    .keyboardType(.numbersAndPunctuation)
                    .autocorrectionDisabled()
                    .textInputAutocapitalization(.characters)
                    .multilineTextAlignment(.center)
                    .font(.title3.monospaced())
                    .focused($focused)
                    .textFieldStyle(.roundedBorder)
                    .submitLabel(.go)
                    .onSubmit(submit)
                    .accessibilityIdentifier("twofactor.code")

                if let error = model.errorMessage {
                    Text(error)
                        .font(.footnote)
                        .foregroundStyle(.red)
                        .multilineTextAlignment(.center)
                        .accessibilityIdentifier("twofactor.error")
                }

                Button(action: submit) {
                    if model.isWorking {
                        ProgressView().frame(maxWidth: .infinity)
                    } else {
                        Text("Verify").frame(maxWidth: .infinity)
                    }
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                .disabled(model.isWorking || trimmedCode.isEmpty)
                .accessibilityIdentifier("twofactor.submit")
            }

            Spacer()

            Button("Sign in with a different account") {
                Task { await model.signOut() }
            }
            .font(.footnote)
            .accessibilityIdentifier("twofactor.cancel")
        }
        .padding(AppTheme.outerPadding)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(AppTheme.dashboardBackground.ignoresSafeArea())
        .onAppear { focused = true }
        .accessibilityIdentifier("twofactor.root")
    }

    private func submit() {
        guard !trimmedCode.isEmpty, !model.isWorking else { return }
        Task { await model.verifyTwoFactor(code: trimmedCode) }
    }
}
