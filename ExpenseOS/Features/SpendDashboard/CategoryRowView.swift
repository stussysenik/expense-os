import SwiftUI
import ExpenseOSCore

struct CategoryRowView: View {
    let category: CategoryBreakdown
    let currencyCode: String

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                Text(category.label)
                    .font(.body.weight(.medium))

                Spacer()

                VStack(alignment: .trailing, spacing: 4) {
                    Text(category.total, format: .currency(code: currencyCode))
                        .font(.body.weight(.semibold))
                        .monospacedDigit()

                    Text("\(category.transactionCount) transactions")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }

            GeometryReader { geometry in
                ZStack(alignment: .leading) {
                    RoundedRectangle(cornerRadius: 2)
                        .fill(Color(uiColor: .systemFill))
                        .frame(height: 4)

                    RoundedRectangle(cornerRadius: 2)
                        .fill(Color.primary.opacity(0.6))
                        .frame(width: geometry.size.width * CGFloat(category.percentage / 100.0), height: 4)
                }
            }
            .frame(height: 4)

            Text(category.percentage.formatted(.percent.precision(.fractionLength(1))))
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .padding(.vertical, 12)
    }
}
