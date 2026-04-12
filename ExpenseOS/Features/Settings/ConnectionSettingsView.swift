import SwiftUI
import ExpenseOSCore

struct ConnectionSettingsView: View {
    @Binding var settings: ConnectionSettings
    let validationMessage: String?
    let onCancel: () -> Void
    let onSave: () -> Void

    var body: some View {
        NavigationStack {
            List {
                Section("Ledger") {
                    Picker("Ledger", selection: $settings.ledgerMode) {
                        ForEach(LedgerMode.allCases) { mode in
                            Text(mode.displayTitle).tag(mode)
                        }
                    }
                    .pickerStyle(.segmented)
                }

                Section("Mode") {
                    Picker("Mode", selection: $settings.mode) {
                        ForEach(ConnectionMode.allCases) { mode in
                            Text(mode.displayName).tag(mode)
                        }
                    }
                    .pickerStyle(.segmented)
                }

                Section("Theme") {
                    Picker("Theme", selection: $settings.theme) {
                        ForEach(ThemeKind.allCases) { theme in
                            Text(theme.displayName).tag(theme)
                        }
                    }
                    .pickerStyle(.segmented)
                }

                Section("Backend") {
                    TextField("API base URL", text: $settings.apiBaseURL)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()

                    TextField("User ID", text: $settings.userID)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()

                    TextField("Poll interval seconds", text: $settings.pollIntervalSeconds)
                        .keyboardType(.numberPad)
                }

                if let validationMessage {
                    Section {
                        Text(validationMessage)
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                }
            }
            .listStyle(.insetGrouped)
            .navigationTitle("Connection")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel", action: onCancel)
                }

                ToolbarItem(placement: .confirmationAction) {
                    Button("Save", action: onSave)
                        .disabled(validationMessage != nil)
                }
            }
        }
    }
}
