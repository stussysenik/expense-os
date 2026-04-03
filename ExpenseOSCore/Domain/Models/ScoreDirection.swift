import Foundation

public enum ScoreDirection: String, Codable, Equatable, Sendable {
    case higherIsBetter
    case higherIsWorse

    public var displayTitle: String {
        switch self {
        case .higherIsBetter:
            "Higher is better"
        case .higherIsWorse:
            "Higher is worse"
        }
    }
}
