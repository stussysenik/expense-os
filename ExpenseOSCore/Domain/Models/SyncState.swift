import SwiftUI

public enum SyncState: String, Codable, Equatable, Sendable {
    case live
    case background
    case stale
    case reauthRequired

    public var displayTitle: String {
        switch self {
        case .live:
            "Live"
        case .background:
            "Background"
        case .stale:
            "Needs refresh"
        case .reauthRequired:
            "Reconnect"
        }
    }

    public var systemImage: String {
        switch self {
        case .live:
            "bolt.horizontal.fill"
        case .background:
            "arrow.triangle.2.circlepath"
        case .stale:
            "clock.arrow.circlepath"
        case .reauthRequired:
            "person.crop.circle.badge.exclamationmark"
        }
    }

    public var tint: Color {
        switch self {
        case .live:
            .mint
        case .background:
            .blue
        case .stale:
            .orange
        case .reauthRequired:
            .red
        }
    }

    public var requiresAttention: Bool {
        self == .stale || self == .reauthRequired
    }
}
