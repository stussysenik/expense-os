import SwiftUI
import ExpenseOSCore

struct InstitutionCardView: View {
    let institution: ConnectedInstitution

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .firstTextBaseline, spacing: 12) {
                VStack(alignment: .leading, spacing: 6) {
                    Text(institution.issuerName)
                        .font(.title3.weight(.semibold))

                    Text(institution.displayName)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }

                Spacer()

                VStack(alignment: .trailing, spacing: 8) {
                    Text(institution.totalOwed, format: .currency(code: institution.currencyCode))
                        .font(.title3.weight(.semibold))
                        .monospacedDigit()

                    Text("total")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }

            HStack(spacing: 12) {
                StatusPillView(
                    title: institution.syncState.displayTitle,
                    systemImage: institution.syncState.systemImage,
                    tint: institution.syncState.tint
                )

                Spacer()

                if let nextDueDate = institution.nextDueDate {
                    Text("Due \(nextDueDate.formatted(.dateTime.month(.abbreviated).day().year()))")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }

            Divider()

            VStack(spacing: 0) {
                ForEach(institution.accounts) { account in
                    AccountRowView(account: account)

                    if account.id != institution.accounts.last?.id {
                        Divider()
                    }
                }
            }
        }
        .padding(.vertical, 16)
        .accessibilityIdentifier("institution.\(institution.id)")
    }
}
