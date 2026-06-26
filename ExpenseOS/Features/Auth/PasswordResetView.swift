import SwiftUI

/// Password-reset flow (task 2.7). Two stages: request a reset code by email,
/// then enter that code plus a new password. Presented as a sheet from `AuthView`.
///
/// The code is delivered by email; in local dev (no `RESEND_API_KEY`) it is logged
/// to the Convex console. Pasting the code mirrors the app's existing
/// second-factor pattern — no universal-link deep linking in this phase.
struct PasswordResetView: View {
    @Bindable var model: ConvexAuthModel
    /// Called after a successful reset, passing the email so the sign-in form can prefill.
    var onResetComplete: (String) -> Void

    @Environment(\.dismiss) private var dismiss

    private enum Stage { case request, confirm }
    private enum Field { case email, code, password }

    @State private var stage: Stage = .request
    @State private var email = ""
    @State private var code = ""
    @State private var newPassword = ""
    @State private var isNewPasswordVisible = false
    @State private var error: String?
    @State private var isWorking = false
    @FocusState private var focused: Field?

    private var trimmedEmail: String { email.trimmingCharacters(in: .whitespaces) }
    private var trimmedCode: String { code.trimmingCharacters(in: .whitespaces) }

    var body: some View {
        NavigationStack {
            Form {
                switch stage {
                case .request: requestStage
                case .confirm: confirmStage
                }

                if let error {
                    Text(error)
                        .font(.footnote)
                        .foregroundStyle(.red)
                        .accessibilityIdentifier("reset.error")
                }
            }
            .navigationTitle("Reset password")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Cancel") { dismiss() }
                }
            }
            .accessibilityIdentifier("reset.root")
        }
    }

    @ViewBuilder
    private var requestStage: some View {
        Section {
            TextField("Email", text: $email)
                .textContentType(.emailAddress)
                .keyboardType(.emailAddress)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .focused($focused, equals: .email)
                .submitLabel(.go)
                .onSubmit(sendCode)
                .accessibilityIdentifier("reset.email")
        } footer: {
            Text("We'll email a one-time code if this address has an account.")
        }

        Section {
            Button(action: sendCode) {
                actionLabel("Send reset code")
            }
            .disabled(isWorking || trimmedEmail.isEmpty)
            .accessibilityIdentifier("reset.send")
        }
    }

    @ViewBuilder
    private var confirmStage: some View {
        Section {
            TextField("Reset code", text: $code)
                .textContentType(.oneTimeCode)
                .autocorrectionDisabled()
                .textInputAutocapitalization(.never)
                .font(.body.monospaced())
                .focused($focused, equals: .code)
                .submitLabel(.next)
                .onSubmit { focused = .password }
                .accessibilityIdentifier("reset.code")

            ZStack(alignment: .trailing) {
                Group {
                    if isNewPasswordVisible {
                        TextField("New password", text: $newPassword)
                    } else {
                        SecureField("New password", text: $newPassword)
                    }
                }
                .textContentType(.newPassword)
                .focused($focused, equals: .password)
                .submitLabel(.go)
                .onSubmit(confirmReset)
                .accessibilityIdentifier("reset.newPassword")

                Button(action: { isNewPasswordVisible.toggle() }) {
                    Image(systemName: isNewPasswordVisible ? "eye.slash.fill" : "eye.fill")
                        .foregroundStyle(.secondary)
                }
                .padding(.trailing, 8)
                .buttonStyle(.plain)
            }
        } header: {
            Text("Enter the code we emailed to \(trimmedEmail)")
        } footer: {
            Text("At least 8 characters, including a letter and a number.")
        }

        Section {
            Button(action: confirmReset) {
                actionLabel("Reset password")
            }
            .disabled(isWorking || trimmedCode.isEmpty || newPassword.isEmpty)
            .accessibilityIdentifier("reset.confirm")
        }
    }

    @ViewBuilder
    private func actionLabel(_ title: String) -> some View {
        if isWorking {
            ProgressView().frame(maxWidth: .infinity)
        } else {
            Text(title).frame(maxWidth: .infinity)
        }
    }

    private func sendCode() {
        guard !trimmedEmail.isEmpty, !isWorking else { return }
        focused = nil
        isWorking = true
        error = nil
        Task {
            let message = await model.requestPasswordReset(email: trimmedEmail)
            isWorking = false
            if let message {
                error = message
            } else {
                stage = .confirm
                focused = .code
            }
        }
    }

    private func confirmReset() {
        guard !trimmedCode.isEmpty, !newPassword.isEmpty, !isWorking else { return }
        focused = nil
        isWorking = true
        error = nil
        Task {
            let message = await model.resetPassword(code: trimmedCode, newPassword: newPassword)
            isWorking = false
            if let message {
                error = message
            } else {
                onResetComplete(trimmedEmail)
                dismiss()
            }
        }
    }
}
