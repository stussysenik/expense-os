import SwiftUI
import ExpenseOSCore

struct InstitutionCardView: View {
    let institution: ConnectedInstitution

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            CardArtView(institution: institution)

            HStack(alignment: .firstTextBaseline) {
                Spacer()

                VStack(alignment: .trailing, spacing: 4) {
                    Text(institution.totalOwed, format: .currency(code: institution.currencyCode))
                        .font(.title3.weight(.semibold))
                        .monospacedDigit()

                    Text("total")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }

            Divider()

            if let nextDueDate = institution.nextDueDate {
                Text("Due \(nextDueDate.formatted(.dateTime.month(.abbreviated).day().year()))")
                    .font(.caption)
                    .foregroundStyle(.secondary)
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
