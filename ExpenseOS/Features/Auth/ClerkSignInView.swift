import SwiftUI

/// Native sign-in form backed by `ClerkSession`.
///
/// Handles two flows:
///   • Email + password → session (no 2FA)
///   • Email + password → TOTP prompt → session (2FA enrolled)
struct ClerkSignInView: View {
    @Bindable var session: ClerkSession
    var onSignedIn: () -> Void

    @State private var email = ""
    @State private var password = ""
    @State private var totpCode = ""
    @FocusState private var focus: Field?

    private enum Field { case email, password, totp }

    var body: some View {
        VStack(spacing: 20) {
            if session.needsSecondFactor {
                totpForm
            } else {
                signInForm
            }
        }
        .onChange(of: session.isAuthenticated) { _, authenticated in
            if authenticated { onSignedIn() }
        }
    }

    // MARK: - Sign-in form

    private var signInForm: some View {
        VStack(spacing: 16) {
            VStack(spacing: 0) {
                field(title: "Email", text: $email, field: .email,
                      contentType: .emailAddress, keyboard: .emailAddress)
                Divider().padding(.leading, AppTheme.cardPadding)
                field(title: "Password", text: $password, field: .password,
                      contentType: .password, secure: true)
            }
            .background(.regularMaterial, in: RoundedRectangle(cornerRadius: AppTheme.compactCornerRadius))

            if let error = session.errorMessage {
                Text(error)
                    .font(.caption)
                    .foregroundStyle(.red)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }

            Button {
                Task { await session.signIn(email: email, password: password) }
            } label: {
                Group {
                    if session.isBusy {
                        ProgressView()
                    } else {
                        Text("Sign In")
                            .font(.headline)
                    }
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 14)
            }
            .buttonStyle(.borderedProminent)
            .disabled(session.isBusy || email.isEmpty || password.isEmpty)
        }
    }

    // MARK: - TOTP form

    private var totpForm: some View {
        VStack(spacing: 16) {
            Text("Two-Factor Verification")
                .font(.headline)

            Text("Enter the 6-digit code from your authenticator app.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)

            TextField("000000", text: $totpCode)
                .keyboardType(.numberPad)
                .textContentType(.oneTimeCode)
                .font(.title2.monospacedDigit())
                .multilineTextAlignment(.center)
                .focused($focus, equals: .totp)
                .padding(AppTheme.cardPadding)
                .background(.regularMaterial, in: RoundedRectangle(cornerRadius: AppTheme.compactCornerRadius))
                .onChange(of: totpCode) { _, new in
                    totpCode = String(new.filter(\.isNumber).prefix(6))
                    if totpCode.count == 6 {
                        Task { await session.verifyTOTP(code: totpCode) }
                    }
                }

            if let error = session.errorMessage {
                Text(error)
                    .font(.caption)
                    .foregroundStyle(.red)
            }

            Button("Use a different account") {
                session.signOut()
            }
            .font(.subheadline)
            .foregroundStyle(.secondary)
        }
        .onAppear { focus = .totp }
    }

    // MARK: - Shared field builder

    private func field(
        title: String,
        text: Binding<String>,
        field: Field,
        contentType: UITextContentType,
        keyboard: UIKeyboardType = .default,
        secure: Bool = false
    ) -> some View {
        LabeledContent(title) {
            Group {
                if secure {
                    SecureField("", text: text)
                } else {
                    TextField("", text: text)
                        .keyboardType(keyboard)
                }
            }
            .textContentType(contentType)
            .autocorrectionDisabled()
            .textInputAutocapitalization(.never)
            .multilineTextAlignment(.trailing)
            .focused($focus, equals: field)
        }
        .padding(AppTheme.cardPadding)
    }
}
