import SwiftUI

/// TOTP enrollment flow (task 3.7): generate a secret, show the QR + manual key,
/// confirm the first code, then reveal recovery codes. Presented as a sheet from
/// Settings. Backed by `TwoFactorModel`.
struct TwoFactorEnrollView: View {
    @Bindable var model: TwoFactorModel
    var onClose: () -> Void

    @State private var code = ""
    @FocusState private var focused: Bool

    private var trimmedCode: String { code.trimmingCharacters(in: .whitespaces) }

    var body: some View {
        NavigationStack {
            Group {
                if let codes = model.recoveryCodes {
                    RecoveryCodesView(codes: codes) {
                        model.acknowledgeRecoveryCodes()
                        onClose()
                    }
                } else if let enrollment = model.enrollment {
                    enrollForm(enrollment)
                } else {
                    ProgressView("Preparing…")
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
            .navigationTitle("Set up two-factor")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                if model.recoveryCodes == nil {
                    ToolbarItem(placement: .topBarLeading) {
                        Button("Cancel") {
                            model.cancelEnrollment()
                            onClose()
                        }
                    }
                }
            }
        }
        .task {
            if model.enrollment == nil && model.recoveryCodes == nil {
                await model.beginEnrollment()
            }
        }
    }

    @ViewBuilder
    private func enrollForm(_ enrollment: TwoFactorModel.Enrollment) -> some View {
        ScrollView {
            VStack(spacing: 20) {
                Text("Scan this with your authenticator app (Google Authenticator, 1Password, …), then enter the 6-digit code it shows.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)

                if let qr = QRCodeImage.make(from: enrollment.otpauthUri) {
                    qr
                        .resizable()
                        .interpolation(.none)
                        .scaledToFit()
                        .frame(width: 200, height: 200)
                        .padding(12)
                        .background(.white, in: RoundedRectangle(cornerRadius: 12))
                        .accessibilityIdentifier("twofactor.enroll.qr")
                }

                VStack(spacing: 4) {
                    Text("Or enter this key manually")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Text(enrollment.secret)
                        .font(.callout.monospaced())
                        .textSelection(.enabled)
                        .accessibilityIdentifier("twofactor.enroll.secret")
                }

                TextField("123 456", text: $code)
                    .textContentType(.oneTimeCode)
                    .keyboardType(.numberPad)
                    .multilineTextAlignment(.center)
                    .font(.title3.monospaced())
                    .focused($focused)
                    .textFieldStyle(.roundedBorder)
                    .submitLabel(.go)
                    .onSubmit(confirm)
                    .accessibilityIdentifier("twofactor.enroll.code")

                if let error = model.errorMessage {
                    Text(error)
                        .font(.footnote)
                        .foregroundStyle(.red)
                        .multilineTextAlignment(.center)
                        .accessibilityIdentifier("twofactor.enroll.error")
                }

                Button(action: confirm) {
                    if model.isWorking {
                        ProgressView().frame(maxWidth: .infinity)
                    } else {
                        Text("Confirm & enable").frame(maxWidth: .infinity)
                    }
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                .disabled(model.isWorking || trimmedCode.count < 6)
                .accessibilityIdentifier("twofactor.enroll.confirm")
            }
            .padding(AppTheme.outerPadding)
        }
    }

    private func confirm() {
        guard trimmedCode.count >= 6, !model.isWorking else { return }
        Task { await model.confirm(code: trimmedCode) }
    }
}
