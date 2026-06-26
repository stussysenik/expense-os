import SwiftUI

/// Plain-language summary of how ExpenseOS handles connected financial data
/// (build-secure-finance-hub task 7.5). Presented at sign-up consent and from
/// Settings. Mirrors the security commitments the backend actually enforces.
struct PrivacyPolicyView: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    Text("ExpenseOS connects to your bank and card accounts to show what you owe, what you've spent, and what's due next. Here's how your data is handled.")
                        .font(.callout)
                        .foregroundStyle(.secondary)

                    section(
                        "Bank connections",
                        "Accounts are linked through Plaid. ExpenseOS receives balances, statement details, and transactions — never your bank login credentials."
                    )
                    section(
                        "Encryption at rest",
                        "The access token for each linked institution is encrypted with AES-256 before it is stored. It is decrypted only momentarily, on the server, to talk to Plaid — and is never sent back to the app or written to logs."
                    )
                    section(
                        "What we compute",
                        "Your data is used only to project your debt, spend, derived Debt Pressure score, and payment plan. The score is an internal model — it is not a FICO or bureau credit score. We do not sell your data."
                    )
                    section(
                        "Retention",
                        "Transaction history is kept for at most 24 months and then automatically deleted."
                    )
                    section(
                        "Deleting your account",
                        "You can disconnect an institution or delete your account at any time. Deletion unlinks every Plaid connection and removes all of your data within 24 hours."
                    )
                    section(
                        "Securing your account",
                        "Passwords are stored only as salted hashes, and you can enable two-factor authentication to protect access to your financial data."
                    )
                }
                .padding(AppTheme.outerPadding)
            }
            .background(AppTheme.dashboardBackground.ignoresSafeArea())
            .navigationTitle("Privacy")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") { dismiss() }
                        .accessibilityIdentifier("privacy.done")
                }
            }
        }
    }

    private func section(_ title: String, _ body: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .font(.headline)
            Text(body)
                .font(.callout)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
