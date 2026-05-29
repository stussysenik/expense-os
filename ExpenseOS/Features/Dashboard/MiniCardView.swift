import SwiftUI
import ExpenseOSCore

/// A compact, Apple Wallet-style miniature credit card thumbnail.
///
/// Designed to sit in a horizontal scroll strip on the dashboard.
/// Tapping opens the full `InstitutionCardView` detail sheet.
/// Uses `CardDesign.forIssuer(_:)` for brand-matched gradient colors,
/// maintaining the standard credit card aspect ratio (85.6 × 53.98 mm ≈ 1.586:1).
struct MiniCardView: View {
    let institution: ConnectedInstitution

    private var design: CardDesign {
        CardDesign.forIssuer(institution.issuerName)
    }

    var body: some View {
        ZStack(alignment: .topLeading) {
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [design.gradientStart, design.gradientEnd],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )

            VStack(alignment: .leading, spacing: 0) {
                Text(institution.issuerName)
                    .font(.system(size: 8, weight: .medium))
                    .foregroundStyle(design.accentColor)

                Spacer()

                Text(institution.displayName)
                    .font(.system(size: 9, weight: .semibold))
                    .foregroundStyle(design.textColor)
                    .lineLimit(1)

                Spacer().frame(height: 4)

                HStack {
                    Spacer()
                    Text(institution.totalOwed, format: .currency(code: institution.currencyCode))
                        .font(.system(size: 10, weight: .bold, design: .rounded))
                        .foregroundStyle(design.textColor)
                        .monospacedDigit()
                }
            }
            .padding(10)
        }
        .frame(width: 120)
        .aspectRatio(1.586, contentMode: .fit)
        .shadow(color: .black.opacity(0.1), radius: 4, x: 0, y: 2)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(institution.issuerName) \(institution.displayName) \(institution.totalOwed.formatted(.currency(code: institution.currencyCode)))")
    }
}
