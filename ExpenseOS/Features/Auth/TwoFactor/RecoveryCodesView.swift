import SwiftUI
import UIKit

/// Displays the one-time set of recovery codes minted at enrollment (task 3.2).
/// Shown exactly once — the server only stores hashes — so the copy was emphatic.
struct RecoveryCodesView: View {
    let codes: [String]
    var onDone: () -> Void

    private let columns = [GridItem(.flexible()), GridItem(.flexible())]

    var body: some View {
        VStack(spacing: 22) {
            VStack(spacing: 8) {
                Image(systemName: "key.horizontal.fill")
                    .font(.system(size: 36, weight: .semibold))
                    .foregroundStyle(.tint)
                Text("Save your recovery codes")
                    .font(.title3.weight(.semibold))
                Text("Each code works once if you lose your authenticator. Store them somewhere safe — you won't be able to see them again.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }

            LazyVGrid(columns: columns, spacing: 10) {
                ForEach(codes, id: \.self) { code in
                    Text(code)
                        .font(.body.monospaced())
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 10)
                        .background(AppTheme.subtleLineColor.opacity(0.5), in: RoundedRectangle(cornerRadius: 8))
                        .textSelection(.enabled)
                }
            }
            .accessibilityIdentifier("twofactor.recoveryCodes")

            Button {
                UIPasteboard.general.string = codes.joined(separator: "\n")
            } label: {
                Label("Copy all", systemImage: "doc.on.doc")
            }
            .font(.callout)

            Spacer()

            Button(action: onDone) {
                Text("I've saved these").frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            .accessibilityIdentifier("twofactor.recoveryCodes.done")
        }
        .padding(AppTheme.outerPadding)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
