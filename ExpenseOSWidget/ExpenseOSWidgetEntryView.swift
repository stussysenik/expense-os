import SwiftUI
import WidgetKit
import ExpenseOSCore

struct ExpenseOSWidgetEntryView: View {
    let entry: ExpenseOSWidgetEntry

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Total owed")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Spacer()
                Label(entry.snapshot.freshness.status.displayTitle, systemImage: entry.snapshot.freshness.status.systemImage)
                    .font(.caption.bold())
                    .foregroundStyle(entry.snapshot.freshness.status.tint)
            }

            Text(entry.snapshot.rollup.totalOwed, format: .currency(code: entry.snapshot.rollup.currencyCode))
                .font(.system(.title, design: .rounded, weight: .bold))
                .monospacedDigit()
                .minimumScaleFactor(0.7)

            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Due in 7d")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Text(entry.snapshot.rollup.dueWithinSevenDays, format: .currency(code: entry.snapshot.rollup.currencyCode))
                        .font(.headline.bold())
                        .monospacedDigit()
                }

                Spacer()

                VStack(alignment: .trailing, spacing: 4) {
                    Text("Updated")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Text(entry.snapshot.generatedAt, style: .relative)
                        .font(.headline.bold())
                }
            }
        }
        .containerBackground(.fill.tertiary, for: .widget)
    }
}
