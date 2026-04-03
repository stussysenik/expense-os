import SwiftUI
import ExpenseOSCore

struct AccountRowView: View {
    let account: ConnectedAccount

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .top, spacing: 16) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(account.displayName)
                        .font(.body.weight(.medium))
                    Text(account.kind.displayTitle)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                Spacer()

                VStack(alignment: .trailing, spacing: 4) {
                    Text(account.currentBalance, format: .currency(code: account.currencyCode))
                        .font(.body.weight(.semibold))
                        .monospacedDigit()

                    Text("current total")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }

            HStack(alignment: .top, spacing: 18) {
                detailColumn(
                    title: "Statement",
                    value: formattedMoney(account.statementBalance, currencyCode: account.currencyCode)
                )

                detailColumn(
                    title: "Minimum",
                    value: formattedMoney(account.minimumDue, currencyCode: account.currencyCode)
                )

                detailColumn(
                    title: "Due",
                    value: formattedDate(account.dueDate)
                )
            }

            HStack(spacing: 12) {
                if let creditLimit = account.creditLimit,
                   let utilizationRatio = account.utilizationRatio {
                    Text("Limit \(creditLimit.formatted(.currency(code: account.currencyCode))) • Utilization \(utilizationRatio.formatted(.percent.precision(.fractionLength(0))))")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                Spacer()

                Text("Updated \(account.updatedAt, format: .dateTime.hour().minute())")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 14)
    }

    @ViewBuilder
    private func detailColumn(title: String, value: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(.caption)
                .foregroundStyle(.secondary)

            Text(value)
                .font(.subheadline.weight(.semibold))
                .monospacedDigit()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func formattedMoney(_ value: Decimal?, currencyCode: String) -> String {
        guard let value else {
            return "Unavailable"
        }

        return value.formatted(.currency(code: currencyCode))
    }

    private func formattedDate(_ date: Date?) -> String {
        guard let date else {
            return "Unavailable"
        }

        return date.formatted(.dateTime.month(.abbreviated).day().year())
    }
}
