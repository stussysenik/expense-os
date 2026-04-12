import SwiftUI
import ExpenseOSCore

/// Apple Wallet-style card art showing issuer branding, product name, and sync status.
///
/// Uses `CardDesign.forIssuer(_:)` to pick brand-appropriate gradients.
/// The card maintains the standard credit card aspect ratio (85.6 x 53.98 mm).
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
        // Credit card aspect ratio: 85.6mm × 53.98mm ≈ 1.586:1
        ZStack(alignment: .topLeading) {
            // Background gradient
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [design.gradientStart, design.gradientEnd],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )

            // Content
            VStack(alignment: .leading, spacing: 0) {
                // Issuer name at top
                Text(issuerName)
                    .font(.caption.weight(.medium))
                    .foregroundStyle(design.accentColor)

                Spacer()

                // Product name in center-bottom area
                Text(productName)
                    .font(.headline.weight(.semibold))
                    .foregroundStyle(design.textColor)

                Spacer()
                    .frame(height: 8)

                // Sync status at bottom
                HStack {
                    Spacer()
                    StatusPillView(
                        title: syncState.displayTitle,
                        systemImage: syncState.systemImage,
                        tint: syncState.tint
                    )
                    .opacity(0.8)
                }
            }
            .padding(16)
        }
        .aspectRatio(1.586, contentMode: .fit)
        .shadow(color: .black.opacity(0.15), radius: 8, x: 0, y: 4)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(issuerName) \(productName)")
    }
}
