import SwiftUI
import WidgetKit
import ExpenseOSCore

struct ExpenseOSWidget: Widget {
    let kind = "ExpenseOSWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: ExpenseOSWidgetProvider()) { entry in
            ExpenseOSWidgetEntryView(entry: entry)
        }
        .configurationDisplayName("Total Owed")
        .description("Shows your aggregated live debt total and upcoming due amounts.")
        .supportedFamilies([.systemSmall, .systemMedium])
    }
}
