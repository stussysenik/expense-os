import SwiftUI
import ExpenseOSCore

/// Apple Wallet-style card art with optional Metal GPU shader for featured issuers.
///
/// - Discovery Student: holographic rainbow cassette shader.
/// - Amex Blue Cash:   electric-blue metallic sweep shader.
/// - Bilt 2.0:         brushed graphite + iridescent logo shader.
/// - All others:       static linear gradient (no shader cost).
///
/// Credit card aspect ratio: 85.6 × 53.98 mm ≈ 1.586 : 1.
struct CardArtView: View {
    let issuerName: String
    let productName: String
    let syncState: SyncState
    let design: CardDesign

    init(institution: ConnectedInstitution) {
        self.issuerName = institution.issuerName
        self.productName = institution.displayName
        self.syncState = institution.syncState
        self.design = CardDesign.forIssuer(institution.issuerName)
    }

    var body: some View {
        ZStack(alignment: .topLeading) {
            cardBackground
            cardContent
        }
        .aspectRatio(1.586, contentMode: .fit)
        .shadow(color: .black.opacity(0.20), radius: 10, x: 0, y: 5)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(issuerName) \(productName)")
    }

    // MARK: - Background

    @ViewBuilder
    private var cardBackground: some View {
        let gradient = LinearGradient(
            colors: [design.gradientStart, design.gradientEnd],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
        let shape = RoundedRectangle(cornerRadius: 14, style: .continuous)

        switch design.shaderKind {
        case .gradient:
            shape.fill(gradient)

        case .holographic:
            TimelineView(.animation(minimumInterval: 1.0 / 60.0, paused: false)) { tl in
                let time = Float(tl.date.timeIntervalSinceReferenceDate)
                shape.fill(gradient)
                    .visualEffect { content, proxy in
                        content.colorEffect(
                            CardShaders.holographic(size: proxy.size, time: time)
                        )
                    }
            }

        case .metallic:
            TimelineView(.animation(minimumInterval: 1.0 / 60.0, paused: false)) { tl in
                let time = Float(tl.date.timeIntervalSinceReferenceDate)
                shape.fill(gradient)
                    .visualEffect { content, proxy in
                        content.colorEffect(
                            CardShaders.metallic(size: proxy.size, time: time)
                        )
                    }
            }

        case .brushed:
            TimelineView(.animation(minimumInterval: 1.0 / 60.0, paused: false)) { tl in
                let time = Float(tl.date.timeIntervalSinceReferenceDate)
                shape.fill(gradient)
                    .visualEffect { content, proxy in
                        content.colorEffect(
                            CardShaders.brushed(size: proxy.size, time: time)
                        )
                    }
            }
        }
    }

    // MARK: - Content overlay (always static, on top of shader)

    private var cardContent: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(issuerName)
                .font(.caption.weight(.medium))
                .foregroundStyle(design.accentColor)

            Spacer()

            Text(productName)
                .font(.headline.weight(.semibold))
                .foregroundStyle(design.textColor)

            Spacer().frame(height: 8)

            HStack {
                Spacer()
                StatusPillView(
                    title: syncState.displayTitle,
                    systemImage: syncState.systemImage,
                    tint: syncState.tint
                )
                .opacity(0.85)
            }
        }
        .padding(16)
    }
}
