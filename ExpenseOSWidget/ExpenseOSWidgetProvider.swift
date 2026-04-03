import Foundation
import WidgetKit
import ExpenseOSCore

struct ExpenseOSWidgetProvider: TimelineProvider {
    private let store = SharedSnapshotStore()

    func placeholder(in context: Context) -> ExpenseOSWidgetEntry {
        ExpenseOSWidgetEntry(
            date: .now,
            snapshot: MockDebtScenario.previewSnapshot()
        )
    }

    func getSnapshot(in context: Context, completion: @escaping (ExpenseOSWidgetEntry) -> Void) {
        completion(loadEntry())
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<ExpenseOSWidgetEntry>) -> Void) {
        let entry = loadEntry()
        let nextRefresh = Calendar.current.date(byAdding: .minute, value: 15, to: .now) ?? .now.addingTimeInterval(900)
        completion(Timeline(entries: [entry], policy: .after(nextRefresh)))
    }

    private func loadEntry() -> ExpenseOSWidgetEntry {
        let snapshot = store.load() ?? MockDebtScenario.previewSnapshot()
        return ExpenseOSWidgetEntry(date: .now, snapshot: snapshot)
    }
}
