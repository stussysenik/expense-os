import SwiftUI
import ExpenseOSCore

struct SpendInstitutionRowView: View {
    let institution: ConnectedInstitution

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(institution.issuerName)
                        .font(.body.weight(.semibold))

                    Text(institution.displayName)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                Spacer()

                StatusPillView(
                    title: institution.syncState.displayTitle,
                    systemImage: institution.syncState.systemImage,
                    tint: institution.syncState.tint
                )
            }
        }
        .padding(.vertical, 14)
    }
}
