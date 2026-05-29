import Foundation

public enum ProviderKind: String, Codable, Equatable, Sendable {
    case plaid
    case mx
    case direct
    case manual
    case psd2

    public var displayTitle: String {
        switch self {
        case .plaid:
            "Plaid"
        case .mx:
            "MX"
        case .direct:
            "Direct"
        case .manual:
            "Manual"
        case .psd2:
            "PSD2"
        }
    }
}
