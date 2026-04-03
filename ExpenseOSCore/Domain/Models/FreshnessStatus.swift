import SwiftUI

public enum FreshnessStatus: String, Codable, Equatable, Sendable {
    case live
    case recent
    case delayed
    case stale

    public var displayTitle: String {
        switch self {
        case .live:
            "Live"
        case .recent:
            "Recent"
        case .delayed:
            "Delayed"
        case .stale:
            "Stale"
        }
    }

    public var systemImage: String {
        switch self {
        case .live:
            "bolt.fill"
        case .recent:
            "clock.badge.checkmark"
        case .delayed:
            "clock.badge.exclamationmark"
        case .stale:
            "exclamationmark.triangle.fill"
        }
    }

    public var tint: Color {
        switch self {
        case .live:
            .mint
        case .recent:
            .teal
        case .delayed:
            .orange
        case .stale:
            .red
        }
    }
}
