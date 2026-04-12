import SwiftUI

enum AppTheme {
    static let outerPadding: CGFloat = 24
    static let cardPadding: CGFloat = 16
    static let sectionSpacing: CGFloat = 28
    static let cardCornerRadius: CGFloat = 20
    static let compactCornerRadius: CGFloat = 14
    static let dashboardBackground = Color(uiColor: .systemBackground)
    static let lineColor = Color(uiColor: .separator).opacity(0.55)
    static let subtleLineColor = Color(uiColor: .separator).opacity(0.24)

    @MainActor static var activeTheme: ThemeKind = .standard

    @MainActor static var isGlassEnabled: Bool {
        activeTheme == .liquidGlass
    }

    @MainActor static var dashboardBackgroundForTheme: Color {
        switch activeTheme {
        case .standard:
            return dashboardBackground
        case .liquidGlass:
            // Slightly tinted background for glass to show through
            return Color(red: 0.95, green: 0.95, blue: 0.97)
        }
    }
}
