import Foundation

public enum ScoreStatus: String, Codable, Equatable, Sendable {
    case available
    case needsProvider
    case insufficientData

    public var displayTitle: String {
        switch self {
        case .available:
            "Available"
        case .needsProvider:
            "Needs provider"
        case .insufficientData:
            "Insufficient data"
        }
    }
}
