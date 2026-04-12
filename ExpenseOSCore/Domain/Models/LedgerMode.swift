import Foundation

public enum LedgerMode: String, CaseIterable, Identifiable, Codable, Equatable, Sendable {
    public var id: String { rawValue }

    case credit
    case debit

    public var displayTitle: String {
        switch self {
        case .credit:
            "Credit"
        case .debit:
            "Debit"
        }
    }
}
