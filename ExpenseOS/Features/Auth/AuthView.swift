import SwiftUI

/// First-factor sign-in / sign-up screen that gates the Appwrite experience.
/// Calm, single-column form consistent with the dashboard's restrained aesthetic.
struct AuthView: View {
    @Bindable var model: AppwriteAuthModel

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
        return mode == .signUp ? agreedToPrivacy : true
    }

    private func submit() {
        guard canSubmit else { return }
        focusedField = nil
        resetConfirmation = nil
        let email = email
        let password = password
        let mode = mode

        Task {
            switch mode {
            case .signIn:
                await model.signIn(email: email, password: password)
            case .signUp:
                await model.signUp(email: email, password: password)
            }
        }
    }
}
