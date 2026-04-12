import Foundation

public enum VelocityTrend: String, Codable, Equatable, Sendable {
    case increasing
    case stable
    case decreasing

    public var displayTitle: String {
        switch self {
        case .increasing:
            "Increasing"
        case .stable:
            "Stable"
        case .decreasing:
            "Decreasing"
        }
    }

    public var systemImage: String {
        switch self {
        case .increasing:
            "arrow.up.right"
        case .stable:
            "arrow.right"
        case .decreasing:
            "arrow.down.right"
        }
    }
}
