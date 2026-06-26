import SwiftUI

/// First-factor sign-in / sign-up screen that gates the Convex experience.
/// Calm, single-column form consistent with the dashboard's restrained aesthetic.
struct AuthView: View {
    @Bindable var model: ConvexAuthModel

    enum Mode: String, CaseIterable {
        case signIn = "Sign in"
        case signUp = "Create account"
    }

    @State private var mode: Mode = .signIn
    @State private var email = ""
    @State private var password = ""
    @State private var isPasswordVisible = false
    @State private var isResetting = false
    @State private var resetConfirmation: String?
    @State private var agreedToPrivacy = false
    @State private var isShowingPrivacy = false
    @FocusState private var focusedField: Field?

    private enum Field { case email, password }

    var body: some View {
        VStack(alignment: .leading, spacing: 28) {
            VStack(alignment: .leading, spacing: 8) {
                Text("ExpenseOS")
                    .font(.largeTitle.weight(.semibold))
                Text("Sign in to see every upcoming payment, centralized.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }

            Picker("Mode", selection: $mode) {
                ForEach(Mode.allCases, id: \.self) { mode in
                    Text(mode.rawValue).tag(mode)
                }
            }
            .pickerStyle(.segmented)
            .accessibilityIdentifier("auth.mode")

            VStack(spacing: 14) {
                TextField("Email", text: $email)
                    .textContentType(.emailAddress)
                    .keyboardType(.emailAddress)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .focused($focusedField, equals: .email)
                    .submitLabel(.next)
                    .onSubmit { focusedField = .password }
                    .accessibilityIdentifier("auth.email")

                ZStack(alignment: .trailing) {
                    Group {
                        if isPasswordVisible {
                            TextField("Password", text: $password)
                        } else {
                            SecureField("Password", text: $password)
                        }
                    }
                    .textContentType(mode == .signUp ? .newPassword : .password)
                    .focused($focusedField, equals: .password)
                    .submitLabel(.go)
                    .onSubmit(submit)
                    .accessibilityIdentifier("auth.password")

                    Button(action: { isPasswordVisible.toggle() }) {
                        Image(systemName: isPasswordVisible ? "eye.slash.fill" : "eye.fill")
                            .foregroundStyle(.secondary)
                    }
                    .padding(.trailing, 8)
                    .accessibilityIdentifier("auth.password.toggle")
                }
            }
            .textFieldStyle(.roundedBorder)

            if let errorMessage = model.errorMessage {
                Text(errorMessage)
                    .font(.footnote)
                    .foregroundStyle(.red)
                    .accessibilityIdentifier("auth.error")
            }

            if let resetConfirmation {
                Text(resetConfirmation)
                    .font(.footnote)
                    .foregroundStyle(.green)
                    .accessibilityIdentifier("auth.resetConfirmation")
            }

            if mode == .signUp {
                HStack(alignment: .top, spacing: 8) {
                    Button { agreedToPrivacy.toggle() } label: {
                        Image(systemName: agreedToPrivacy ? "checkmark.square.fill" : "square")
                            .foregroundStyle(agreedToPrivacy ? Color.accentColor : .secondary)
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("auth.consent.toggle")

                    (Text("I agree to the ")
                        + Text("Privacy Policy").underline().foregroundColor(.accentColor))
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .onTapGesture { isShowingPrivacy = true }
                        .accessibilityIdentifier("auth.consent.label")
                }
            }

            Button(action: submit) {
                HStack {
                    if model.isWorking {
                        ProgressView().controlSize(.small)
                    }
                    Text(mode.rawValue)
                        .frame(maxWidth: .infinity)
                }
                .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            .disabled(!canSubmit)
            .accessibilityIdentifier("auth.submit")

            if mode == .signIn {
                Button("Forgot password?") {
                    model.clearError()
                    isResetting = true
                }
                .font(.footnote)
                .accessibilityIdentifier("auth.forgotPassword")

                Text("Demo: spike@expenseos.dev · Password123")
                    .font(.caption2.monospaced())
                    .foregroundStyle(.tertiary)
            }

            Spacer()
        }
        .padding(AppTheme.outerPadding)
        .background(AppTheme.dashboardBackground.ignoresSafeArea())
        .sheet(isPresented: $isResetting) {
            PasswordResetView(model: model) { resetEmail in
                email = resetEmail
                password = ""
                mode = .signIn
                resetConfirmation = "Password reset. Sign in with your new password."
            }
        }
        .sheet(isPresented: $isShowingPrivacy) {
            PrivacyPolicyView()
        }
    }

    private var canSubmit: Bool {
        guard !model.isWorking, !email.isEmpty, !password.isEmpty else { return false }
        // Creating an account requires agreeing to the privacy policy (task 7.5).
        return mode == .signUp ? agreedToPrivacy : true
    }

    private func submit() {
        guard canSubmit else { return }
        focusedField = nil
        resetConfirmation = nil
        let email = email
        let password = password
        let mode = mode
        
        // Applying Temporal.io principles for durable execution and retries
        Task {
            var attempts = 0
            let maxAttempts = 3
            var success = false
            
            while attempts < maxAttempts && !success {
                attempts += 1
                switch mode {
                case .signIn:
                    await model.signIn(email: email, password: password)
                case .signUp:
                    await model.signUp(email: email, password: password)
                }
                
                // If the model error is empty after awaiting, it's considered a success
                if model.errorMessage == nil {
                    success = true
                } else if attempts < maxAttempts {
                    // Exponential backoff for temporal.io retry principles
                    let delay = UInt64(pow(2.0, Double(attempts))) * 500_000_000 // 1s, 2s, 4s...
                    try? await Task.sleep(nanoseconds: delay)
                    model.clearError() // clear before retrying
                }
            }
        }
    }
}
