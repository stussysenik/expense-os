import SwiftUI

struct GlassCardModifier: ViewModifier {
    @Environment(\.colorScheme) private var colorScheme
    let cornerRadius: CGFloat
    let isEnabled: Bool

    init(cornerRadius: CGFloat = AppTheme.cardCornerRadius, isEnabled: Bool = true) {
        self.cornerRadius = cornerRadius
        self.isEnabled = isEnabled
    }

    func body(content: Content) -> some View {
        let isDark = colorScheme == .dark
        if isEnabled {
            content
                .glassMaterial(cornerRadius: cornerRadius)
                .visualEffect { view, proxy in
                    view.layerEffect(
                        LiquidGlassShaders.liquidGlass(
                            size: proxy.size,
                            intensity: isDark ? 0.6 : 1.0
                        ),
                        maxSampleOffset: CGSize(width: 5, height: 5)
                    )
                }
        } else {
            content
        }
    }
}

extension View {
    func glassCard(
        cornerRadius: CGFloat = AppTheme.cardCornerRadius,
        isEnabled: Bool = true
    ) -> some View {
        modifier(GlassCardModifier(cornerRadius: cornerRadius, isEnabled: isEnabled))
    }
}
