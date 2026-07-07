import SwiftUI

/// Basic account settings reached from the dashboard. Shows the signed-in account
/// and sign-out. Simplified for Appwrite-backed auth (Phase 1).
struct SettingsView: View {
    let email: String
    var onSignOut: () -> Void
    var onClose: () -> Void

    @State private var isShowingPrivacy = false

    var body: some View {
        NavigationStack {
            Form {
                Section("Account") {
                    LabeledContent("Email", value: email)
                        .accessibilityIdentifier("settings.email")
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
        }
    }
}
