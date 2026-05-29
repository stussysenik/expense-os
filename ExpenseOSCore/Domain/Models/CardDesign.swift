import SwiftUI

/// Which GPU shader to apply on top of the card gradient.
public enum ShaderKind: Sendable {
    /// Static linear gradient — no Metal shader. Used for all non-featured issuers.
    case gradient
    /// Diagonal rainbow holographic band. Used for Discovery Student.
    case holographic
    /// Sweeping anisotropic metallic streak. Used for Amex Blue Cash.
    case metallic
    /// Directional brushed-metal noise + iridescent logo spot. Used for Bilt 2.0.
    case brushed
}

/// Visual design properties for credit/debit card art.
///
/// Maps issuer names to brand-appropriate gradient colors,
/// producing Apple Wallet-style card visuals in the dashboard.
public struct CardDesign: Equatable, Sendable {
    public let gradientStart: Color
    public let gradientEnd: Color
    public let textColor: Color
    public let accentColor: Color
    public let shaderKind: ShaderKind

    public init(
        gradientStart: Color,
        gradientEnd: Color,
        textColor: Color = .white,
        accentColor: Color = .white.opacity(0.6),
        shaderKind: ShaderKind = .gradient
    ) {
        self.gradientStart = gradientStart
        self.gradientEnd = gradientEnd
        self.textColor = textColor
        self.accentColor = accentColor
        self.shaderKind = shaderKind
    }

    public static func ==(lhs: CardDesign, rhs: CardDesign) -> Bool {
        lhs.gradientStart == rhs.gradientStart &&
        lhs.gradientEnd == rhs.gradientEnd &&
        lhs.textColor == rhs.textColor &&
        lhs.accentColor == rhs.accentColor
    }

    /// Returns a brand-matched card design for the given issuer name.
    ///
    /// Matching is case-insensitive and uses substring containment,
    /// so "Chase Sapphire" will match the Chase design.
    public static func forIssuer(_ issuerName: String) -> CardDesign {
        switch issuerName.lowercased() {
        // American Express — electric blue metallic
        case let name where name.contains("amex") || name.contains("american express"):
            return CardDesign(
                gradientStart: Color(red: 0.0, green: 0.42, blue: 0.85),
                gradientEnd: Color(red: 0.0, green: 0.07, blue: 0.38),
                shaderKind: .metallic
            )
        // Chase
        case let name where name.contains("chase"):
            return CardDesign(
                gradientStart: Color(red: 0.039, green: 0.239, blue: 0.569),
                gradientEnd: Color(red: 0.0, green: 0.251, blue: 0.502)
            )
        // Discover — holographic cassette card
        case let name where name.contains("discover"):
            return CardDesign(
                gradientStart: Color(red: 1.0, green: 0.38, blue: 0.0),
                gradientEnd: Color(red: 0.85, green: 0.28, blue: 0.0),
                shaderKind: .holographic
            )
        // Best Buy / Citi
        case let name where name.contains("best buy"):
            return CardDesign(
                gradientStart: Color(red: 1.0, green: 0.816, blue: 0.0),
                gradientEnd: Color(red: 0.102, green: 0.102, blue: 0.18),
                textColor: .black
            )
        // Bank of America
        case let name where name.contains("bank of america") || name.contains("bofa"):
            return CardDesign(
                gradientStart: Color(red: 0.863, green: 0.078, blue: 0.235),
                gradientEnd: Color(red: 0.545, green: 0.0, blue: 0.0)
            )
        // Bilt — brushed graphite 2.0
        case let name where name.contains("bilt"):
            return CardDesign(
                gradientStart: Color(red: 0.07, green: 0.07, blue: 0.09),
                gradientEnd: Color(red: 0.16, green: 0.16, blue: 0.20),
                accentColor: Color.white.opacity(0.4),
                shaderKind: .brushed
            )
        // Capital One
        case let name where name.contains("capital one"):
            return CardDesign(
                gradientStart: Color(red: 0.0, green: 0.427, blue: 0.267),
                gradientEnd: Color(red: 0.0, green: 0.302, blue: 0.188)
            )
        // Fio banka (Czech)
        case let name where name.contains("fio"):
            return CardDesign(
                gradientStart: Color(red: 0.0, green: 0.608, blue: 0.282),
                gradientEnd: Color(red: 0.0, green: 0.4, blue: 0.2)
            )
        // Komercni banka (Czech)
        case let name where name.contains("komerční") || name.contains("komercni") || name.contains("kb"):
            return CardDesign(
                gradientStart: Color(red: 0.886, green: 0.0, blue: 0.114),
                gradientEnd: Color(red: 0.6, green: 0.0, blue: 0.08)
            )
        // Ceska sporitelna
        case let name where name.contains("sporitelna") || name.contains("česká"):
            return CardDesign(
                gradientStart: Color(red: 0.0, green: 0.357, blue: 0.71),
                gradientEnd: Color(red: 0.0, green: 0.247, blue: 0.502)
            )
        // Gold cards
        case let name where name.contains("gold"):
            return CardDesign(
                gradientStart: Color(red: 0.831, green: 0.686, blue: 0.216),
                gradientEnd: Color(red: 0.647, green: 0.494, blue: 0.098),
                textColor: Color(red: 0.15, green: 0.1, blue: 0.0)
            )
        // Default — monochrome
        default:
            return CardDesign(
                gradientStart: Color(red: 0.25, green: 0.25, blue: 0.28),
                gradientEnd: Color(red: 0.15, green: 0.15, blue: 0.17)
            )
        }
    }
}
