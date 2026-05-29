import SwiftUI
import ExpenseOSCore

struct SpendHeroCardView: View {
    let snapshot: SpendSnapshot

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            Text("Total spent this month")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)

            Text(snapshot.rollup.totalSpent, format: .currency(code: snapshot.rollup.currencyCode))
                .font(.system(size: 42, weight: .semibold, design: .default))
                .monospacedDigit()
                .minimumScaleFactor(0.75)

            Divider()

            LazyVGrid(
                columns: [
                    GridItem(.flexible(), alignment: .leading),
                    GridItem(.flexible(), alignment: .leading)
                ],
                alignment: .leading,
                spacing: 16
            ) {
                DashboardMetricCardView(
                    title: "Daily avg",
                    value: snapshot.rollup.dailyAverage.formatted(.currency(code: snapshot.rollup.currencyCode)),
                    caption: "average"
                )

                DashboardMetricCardView(
                    title: "Transactions",
                    value: "\(snapshot.rollup.transactionCount)",
                    caption: "this period"
                )

                DashboardMetricCardView(
                    title: "Velocity",
                    value: snapshot.rollup.velocityTrend.displayTitle,
                    caption: velocityCaption
                )

                DashboardMetricCardView(
                    title: "Coverage",
                    value: "\(snapshot.rollup.accountCount) accounts",
                    caption: "\(snapshot.rollup.institutionCount) institutions"
                )
            }

            Divider()

            HStack(alignment: .firstTextBaseline, spacing: 12) {
                StatusPillView(
                    title: snapshot.freshness.status.displayTitle,
                    systemImage: snapshot.freshness.status.systemImage,
                    tint: snapshot.freshness.status.tint
                )

                Spacer()

                Text("Updated \(snapshot.generatedAt, format: .dateTime.hour().minute())")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 6)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("spend.hero")
    }

    private var velocityCaption: String {
        snapshot.rollup.velocityTrend.systemImage
    }
}
