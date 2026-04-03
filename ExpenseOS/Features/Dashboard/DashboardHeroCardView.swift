import SwiftUI
import ExpenseOSCore

struct DashboardHeroCardView: View {
    let snapshot: DebtSnapshot

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            Text("Total owed now")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)

            Text(snapshot.rollup.totalOwed, format: .currency(code: snapshot.rollup.currencyCode))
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
                    title: "Due in 7d",
                    value: snapshot.rollup.dueWithinSevenDays.formatted(.currency(code: snapshot.rollup.currencyCode)),
                    caption: "minimums"
                )

                DashboardMetricCardView(
                    title: "Due in 30d",
                    value: snapshot.rollup.dueWithinThirtyDays.formatted(.currency(code: snapshot.rollup.currencyCode)),
                    caption: "minimums"
                )

                DashboardMetricCardView(
                    title: "Next due",
                    value: nextDueDateText,
                    caption: ""
                )

                DashboardMetricCardView(
                    title: "Coverage",
                    value: "\(snapshot.rollup.accountCount) cards",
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
        .accessibilityIdentifier("dashboard.hero")
    }

    private var nextDueDateText: String {
        guard let nextDueDate = snapshot.rollup.nextDueDate else {
            return "Unknown"
        }

        return nextDueDate.formatted(.dateTime.month(.abbreviated).day().year())
    }
}
