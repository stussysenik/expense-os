import SwiftUI

// Phosphor Icons — MIT License — https://phosphoricons.com
// Embedded as SwiftUI shapes to avoid external dependencies.

enum PhosphorIcon {
    /// Phosphor "CreditCard" (regular, 256×256 viewBox)
    struct CreditCard: Shape {
        func path(in rect: CGRect) -> Path {
            let scaleX = rect.width / 256
            let scaleY = rect.height / 256
            var path = Path()

            // Card body — rounded rect outline
            // M224,56H32A16,16,0,0,0,16,72V192a16,16,0,0,0,16,16H224a16,16,0,0,0,16-16V72A16,16,0,0,0,224,56Z
            // Top stripe: M32,72H224V96H32Z
            // Bottom details: small rects for card number indicators

            // Outer card shape
            path.addRoundedRect(
                in: CGRect(
                    x: 16 * scaleX, y: 56 * scaleY,
                    width: 224 * scaleX, height: 152 * scaleY
                ),
                cornerSize: CGSize(width: 16 * scaleX, height: 16 * scaleY)
            )

            // Magnetic stripe
            path.addRect(CGRect(
                x: 16 * scaleX, y: 72 * scaleY,
                width: 224 * scaleX, height: 28 * scaleY
            ))

            // Chip rectangle
            path.addRoundedRect(
                in: CGRect(
                    x: 40 * scaleX, y: 120 * scaleY,
                    width: 40 * scaleX, height: 28 * scaleY
                ),
                cornerSize: CGSize(width: 4 * scaleX, height: 4 * scaleY)
            )

            // Card number dots row
            let dotY = 172 * scaleY
            let dotSize = 8 * min(scaleX, scaleY)
            for group in 0..<4 {
                for dot in 0..<4 {
                    let x = (40 + CGFloat(group) * 48 + CGFloat(dot) * 10) * scaleX
                    if group < 3 {
                        path.addEllipse(in: CGRect(
                            x: x, y: dotY,
                            width: dotSize, height: dotSize
                        ))
                    }
                }
            }

            // Last four digits placeholder — small rectangles
            for i in 0..<4 {
                let x = (184 + CGFloat(i) * 12) * scaleX
                path.addRoundedRect(
                    in: CGRect(
                        x: x, y: dotY,
                        width: 8 * scaleX, height: dotSize
                    ),
                    cornerSize: CGSize(width: 1.5 * scaleX, height: 1.5 * scaleY)
                )
            }

            return path
        }
    }
}

extension View {
    /// Renders a Phosphor icon as a template image at the given point size.
    func phosphorIcon(_ icon: some Shape, size: CGFloat = 20) -> some View {
        icon
            .fill(.primary)
            .frame(width: size, height: size)
    }
}
