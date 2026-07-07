import SwiftUI

/// Password-reset flow. Sends a recovery email via Appwrite with a deep-link
/// (`expenseos://reset-password`) that includes the userId and secret. The user
/// taps the link in their email to complete the reset — manual code entry was
/// Convex-specific and doesn't map to Appwrite's native recovery API.
struct PasswordResetView: View {
    @Bindable var model: AppwriteAuthModel
    /// Called after a successful reset, passing the email so the sign-in form can prefill.
    var onResetComplete: (String) -> Void

    @Environment(\.dismiss) private var dismiss

    @State private var email = ""
    @State private var error: String?
    @State private var isWorking = false
    @State private var emailSent = false
    @FocusState private var focused: Bool

    private var trimmedEmail: String { email.trimmingCharacters(in: .whitespaces) }

    var body: some View {
        NavigationStack {
            Form {
                if emailSent {
                    Section {
                        Label("Check your email", systemImage: "envelope.badge.fill")
                            .font(.headline)
                        Text("We sent a password reset link to **\(trimmedEmail)**. Tap the link in the email to create a new password.")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }

                    Section {
                        Button("Didn't receive the email? Send again") {
                            sendReset()
                        }
                        .font(.footnote)
                        .frame(maxWidth: .infinity)
                        .disabled(isWorking)
                        .accessibilityIdentifier("reset.resend")

                        Button("Use a different email") {
                            emailSent = false
                            email = ""
                        }
                        .font(.footnote)
                        .frame(maxWidth: .infinity)
                        .disabled(isWorking)
                    }

                    Section {
                        Button("Done") {
                            onResetComplete(trimmedEmail)
                            dismiss()
                        }
                        .frame(maxWidth: .infinity)
                        .accessibilityIdentifier("reset.done")
                    }
                } else {
                    Section {
                        TextField("Email", text: $email)
                            .textContentType(.emailAddress)
                            .keyboardType(.emailAddress)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                            .focused($focused)
                            .submitLabel(.go)
                            .onSubmit(sendReset)
                            .accessibilityIdentifier("reset.email")
                    } footer: {
                        Text("We'll email a password reset link if this address has an account.")
                    }

                    if let error {
                        Section {
                            Text(error)
                                .font(.footnote)
                                .foregroundStyle(.red)
                                .accessibilityIdentifier("reset.error")
                        }
                    }

                    Section {
                        Button(action: sendReset) {
                            if isWorking {
                                ProgressView().frame(maxWidth: .infinity)
                            } else {
                                Text("Send reset link").frame(maxWidth: .infinity)
                            }
                        }
                        .disabled(isWorking || trimmedEmail.isEmpty)
                        .accessibilityIdentifier("reset.send")
                    }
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

    private func sendReset() {
        guard !trimmedEmail.isEmpty, !isWorking else { return }
        focused = false
        isWorking = true
        error = nil
        Task {
            let message = await model.requestPasswordReset(email: trimmedEmail)
            isWorking = false
            if let message {
                error = message
            } else {
                emailSent = true
            }
        }
    }
}
