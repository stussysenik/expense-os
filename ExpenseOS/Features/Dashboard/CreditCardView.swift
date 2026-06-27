import SwiftUI

/// A premium, motion-reactive representation of a real credit card — the
/// Wise / Cash App / Revolut aesthetic — rendered entirely natively: a
/// `MeshGradient` base tinted per issuer, a Metal holographic foil overlay
/// (`HolographicCard.metal`) that drifts over time and reacts to device tilt,
/// and the card's live balance / due date on the face.
///
/// Deliberately breaks the app's otherwise austere visual language: the cards are
/// the one place we let the UI be tactile.
struct CreditCardView: View {
    let card: ConvexCard
    let currencyCode: String
    var motion: CardMotion

    private var palette: CardPalette { CardPalette.forIssuer(card.name) }

    var body: some View {
        ZStack {
            // Base: per-issuer mesh gradient.
            MeshGradient(
                width: 3,
                height: 3,
                points: CardPalette.meshPoints,
                colors: palette.colors
            )

            // Holographic foil, time- and tilt-driven, clipped to the card.
            foil

            content
        }
        .aspectRatio(1.586, contentMode: .fit) // ISO/IEC 7810 ID-1 (credit-card ratio)
        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .stroke(.white.opacity(0.18), lineWidth: 1)
        )
        .shadow(color: palette.shadow.opacity(0.45), radius: 18, x: 0, y: 12)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityText)
        .accessibilityIdentifier("card.\(card.id)")
    }

    private var foil: some View {
        TimelineView(.animation) { context in
            // Keep the magnitude small so it survives the cast to Float cleanly.
            let t = Float(context.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 1000))
            GeometryReader { geo in
                Rectangle()
                    .fill(.white)
                    .colorEffect(
                        ShaderLibrary.holographicFoil(
                            .float2(geo.size),
                            .float(t),
                            .float2(Float(motion.roll), Float(motion.pitch))
                        )
                    )
            }
            .blendMode(.colorDodge)
            .opacity(0.5)
        }
        .allowsHitTesting(false)
    }

    private var content: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .top) {
                Text(card.name)
                    .font(.subheadline.weight(.semibold))
                    .lineLimit(1)
                Spacer(minLength: 8)
                Text(palette.network)
                    .font(.callout.weight(.heavy).italic())
            }

            Spacer(minLength: 0)

            chip
                .padding(.bottom, 14)

            Text("••••  ••••  ••••  ••••")
                .font(.system(.callout, design: .rounded).weight(.semibold))
                .tracking(2)
                .padding(.bottom, 14)

            HStack(alignment: .lastTextBaseline) {
                faceField("BALANCE", card.currentBalance.formatted(.currency(code: currencyCode)))
                Spacer()
                faceField(card.overdue ? "OVERDUE" : "DUE", dueText, alignment: .trailing)
            }
        }
        .padding(20)
        .foregroundStyle(.white)
        .shadow(color: .black.opacity(0.35), radius: 3, x: 0, y: 1)
    }

    private var chip: some View {
        RoundedRectangle(cornerRadius: 5, style: .continuous)
            .fill(
                LinearGradient(
                    colors: [Color(red: 0.86, green: 0.72, blue: 0.42), Color(red: 0.70, green: 0.56, blue: 0.28)],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
            )
            .frame(width: 38, height: 28)
            .overlay(
                RoundedRectangle(cornerRadius: 5, style: .continuous)
                    .stroke(.white.opacity(0.25), lineWidth: 0.5)
            )
    }

    private func faceField(_ label: String, _ value: String, alignment: HorizontalAlignment = .leading) -> some View {
        VStack(alignment: alignment, spacing: 2) {
            Text(label)
                .font(.caption2.weight(.semibold))
                .tracking(0.5)
                .foregroundStyle(.white.opacity(0.75))
            Text(value)
                .font(.callout.weight(.semibold))
                .monospacedDigit()
                .foregroundStyle(card.overdue ? Color(red: 1, green: 0.82, blue: 0.82) : .white)
        }
    }

    private var dueText: String {
        guard let raw = card.dueDate, let date = Self.inputFormatter.date(from: raw) else { return "—" }
        return Self.displayFormatter.string(from: date)
    }

    private var accessibilityText: String {
        let balance = card.currentBalance.formatted(.currency(code: currencyCode))
        let due = card.dueDate == nil ? "" : ", due \(dueText)"
        return "\(card.name), balance \(balance)\(due)\(card.overdue ? ", overdue" : "")"
    }

    private static let inputFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter
    }()

    private static let displayFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateFormat = "MMM d"
        return formatter
    }()
}

/// A wallet-style, horizontally paging row of credit cards. Shares one `CardMotion`
/// so every visible card reacts to the same device tilt.
struct CreditCardCarousel: View {
    let cards: [ConvexCard]
    let currencyCode: String

    @State private var motion = CardMotion()

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 16) {
                ForEach(cards) { card in
                    CreditCardView(card: card, currencyCode: currencyCode, motion: motion)
                        .containerRelativeFrame(.horizontal, count: 1, spacing: 16)
                }
            }
            .scrollTargetLayout()
        }
        .scrollTargetBehavior(.viewAligned)
        .scrollClipDisabled()
        .onAppear { motion.start() }
        .onDisappear { motion.stop() }
        .accessibilityIdentifier("cards.carousel")
    }
}

/// Issuer-derived colourway + network mark. Inference is name-based and best-effort;
/// the default is a neutral indigo so an unknown issuer still looks intentional.
struct CardPalette {
    let colors: [Color]
    let network: String
    let shadow: Color

    /// 3×3 grid for `MeshGradient` — fixed; the motion comes from the foil overlay.
    static let meshPoints: [SIMD2<Float>] = [
        [0.0, 0.0], [0.5, 0.0], [1.0, 0.0],
        [0.0, 0.5], [0.5, 0.5], [1.0, 0.5],
        [0.0, 1.0], [0.5, 1.0], [1.0, 1.0]
    ]

    static func forIssuer(_ name: String) -> CardPalette {
        let lower = name.lowercased()
        let network = inferNetwork(lower)

        func ramp(_ a: Color, _ b: Color, _ c: Color) -> [Color] {
            [a, a, b, a, b, c, b, c, c]
        }

        switch true {
        case lower.contains("amex"), lower.contains("american express"), lower.contains("platinum"):
            return CardPalette(
                colors: ramp(Color(red: 0.36, green: 0.40, blue: 0.46),
                             Color(red: 0.55, green: 0.60, blue: 0.66),
                             Color(red: 0.78, green: 0.82, blue: 0.86)),
                network: "AMEX", shadow: .gray)
        case lower.contains("chase"), lower.contains("sapphire"):
            return CardPalette(
                colors: ramp(Color(red: 0.04, green: 0.13, blue: 0.34),
                             Color(red: 0.07, green: 0.24, blue: 0.52),
                             Color(red: 0.16, green: 0.45, blue: 0.78)),
                network: network ?? "VISA", shadow: .blue)
        case lower.contains("apple"):
            return CardPalette(
                colors: ramp(Color(red: 0.82, green: 0.82, blue: 0.84),
                             Color(red: 0.92, green: 0.92, blue: 0.94),
                             Color(red: 0.74, green: 0.74, blue: 0.77)),
                network: "MASTERCARD", shadow: .black)
        case lower.contains("capital one"), lower.contains("quicksilver"), lower.contains("venture"):
            return CardPalette(
                colors: ramp(Color(red: 0.10, green: 0.14, blue: 0.20),
                             Color(red: 0.55, green: 0.10, blue: 0.13),
                             Color(red: 0.82, green: 0.18, blue: 0.20)),
                network: network ?? "VISA", shadow: .red)
        case lower.contains("discover"):
            return CardPalette(
                colors: ramp(Color(red: 0.20, green: 0.16, blue: 0.12),
                             Color(red: 0.78, green: 0.44, blue: 0.13),
                             Color(red: 0.95, green: 0.62, blue: 0.18)),
                network: "DISCOVER", shadow: .orange)
        case lower.contains("citi"):
            return CardPalette(
                colors: ramp(Color(red: 0.06, green: 0.20, blue: 0.34),
                             Color(red: 0.10, green: 0.40, blue: 0.60),
                             Color(red: 0.20, green: 0.62, blue: 0.80)),
                network: network ?? "MASTERCARD", shadow: .blue)
        default:
            return CardPalette(
                colors: ramp(Color(red: 0.18, green: 0.16, blue: 0.42),
                             Color(red: 0.35, green: 0.22, blue: 0.62),
                             Color(red: 0.55, green: 0.30, blue: 0.78)),
                network: network ?? "CARD", shadow: .indigo)
        }
    }

    private static func inferNetwork(_ lower: String) -> String? {
        if lower.contains("visa") { return "VISA" }
        if lower.contains("mastercard") || lower.contains("master card") { return "MASTERCARD" }
        if lower.contains("amex") || lower.contains("american express") { return "AMEX" }
        if lower.contains("discover") { return "DISCOVER" }
        return nil
    }
}
