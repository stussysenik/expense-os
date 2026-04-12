import Foundation

enum ThemeKind: String, CaseIterable, Identifiable {
    case standard
    case liquidGlass

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .standard: "Default"
        case .liquidGlass: "Glass"
        }
    }
}
