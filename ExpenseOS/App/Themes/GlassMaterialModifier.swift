import SwiftUI

struct GlassMaterialModifier: ViewModifier {
    let cornerRadius: CGFloat
    let tintColor: Color
    let tintOpacity: Double

    init(
        cornerRadius: CGFloat = AppTheme.cardCornerRadius,
        tintColor: Color = .white,
        tintOpacity: Double = 0.08
    ) {
        self.cornerRadius = cornerRadius
        self.tintColor = tintColor
        self.tintOpacity = tintOpacity
    }

    func body(content: Content) -> some View {
        content
            .background {
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .fill(.ultraThinMaterial)
                    .overlay {
                        RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                            .fill(tintColor.opacity(tintOpacity))
                    }
                    .overlay {
                        RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                            .strokeBorder(
                                LinearGradient(
                                    colors: [
                                        .white.opacity(0.3),
                                        .white.opacity(0.05)
                                    ],
                                    startPoint: .topLeading,
                                    endPoint: .bottomTrailing
                                ),
                                lineWidth: 0.5
                            )
                    }
            }
            .shadow(color: .black.opacity(0.08), radius: 12, x: 0, y: 4)
    }
}

extension View {
    func glassMaterial(
        cornerRadius: CGFloat = AppTheme.cardCornerRadius,
        tintColor: Color = .white,
        tintOpacity: Double = 0.08
    ) -> some View {
        modifier(GlassMaterialModifier(
            cornerRadius: cornerRadius,
            tintColor: tintColor,
            tintOpacity: tintOpacity
        ))
    }
}
