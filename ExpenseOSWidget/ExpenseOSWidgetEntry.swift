import Foundation
import WidgetKit
import ExpenseOSCore

struct ExpenseOSWidgetEntry: TimelineEntry {
    let date: Date
    let snapshot: DebtSnapshot
}
