import Foundation
import SwiftUI

/// Client-side analogue of a durable-execution retry policy (Temporal-style):
/// a transient failure shouldn't surface as an error — it should back off and
/// be retried until a bounded budget is exhausted. Backoff is exponential with
/// full jitter (AWS "Exponential Backoff and Jitter") so reconnecting clients
/// don't thunder against the backend in lockstep.
struct RetryPolicy: Equatable {
    /// Number of consecutive failures tolerated before surfacing a terminal error.
    var maxAttempts: Int
    /// First-retry delay, doubled each subsequent attempt (seconds).
    var baseDelay: Double
    /// Ceiling on any single backoff (seconds).
    var maxDelay: Double

    static let `default` = RetryPolicy(maxAttempts: 6, baseDelay: 0.4, maxDelay: 10)

    /// Delay before the given 1-based attempt. Full jitter: a uniform sample in
    /// `0...cap`, where `cap` is the capped exponential window.
    func delay(forAttempt attempt: Int) -> Duration {
        let exponent = Double(max(0, attempt - 1))
        let cap = min(maxDelay, baseDelay * pow(2.0, exponent))
        return .seconds(Double.random(in: 0...max(0, cap)))
    }
}

// MARK: - Skeleton loading

/// A single shimmering placeholder block. Self-contained: a filled rounded rect
/// with a highlight sweeping across it. Hidden from accessibility — a skeleton is
/// a visual affordance, not content.
struct SkeletonBlock: View {
    var width: CGFloat?
    var height: CGFloat
    var cornerRadius: CGFloat = 8

    @State private var animate = false

    init(width: CGFloat? = nil, height: CGFloat, cornerRadius: CGFloat = 8) {
        self.width = width
        self.height = height
        self.cornerRadius = cornerRadius
    }

    var body: some View {
        RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
            .fill(Color(uiColor: .quaternarySystemFill))
            .frame(width: width, height: height)
            .frame(maxWidth: width == nil ? .infinity : nil, alignment: .leading)
            .overlay {
                GeometryReader { geo in
                    LinearGradient(
                        colors: [.clear, Color(uiColor: .systemBackground).opacity(0.55), .clear],
                        startPoint: .leading,
                        endPoint: .trailing
                    )
                    .frame(width: geo.size.width * 0.5)
                    .offset(x: animate ? geo.size.width : -geo.size.width * 0.6)
                }
                .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
            }
            .onAppear {
                withAnimation(.easeInOut(duration: 1.1).repeatForever(autoreverses: false)) {
                    animate = true
                }
            }
            .accessibilityHidden(true)
    }
}

/// A faithful skeleton of the dashboard while the first snapshot is in flight, so
/// the layout doesn't pop in. Mirrors the real hero → metrics → score → cards rhythm.
struct DashboardSkeleton: View {
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: AppTheme.sectionSpacing) {
                // Hero: label + one big number.
                VStack(alignment: .leading, spacing: 18) {
                    SkeletonBlock(width: 110, height: 12)
                    SkeletonBlock(width: 220, height: 40, cornerRadius: 10)
                    Divider()
                    LazyVGrid(columns: Self.twoColumns, alignment: .leading, spacing: 16) {
                        ForEach(0..<4, id: \.self) { _ in metricSkeleton }
                    }
                }
                .padding(.vertical, 6)

                // Score card.
                cardSkeleton(lines: 2)

                // Spend.
                VStack(alignment: .leading, spacing: 12) {
                    SkeletonBlock(width: 140, height: 12)
                    LazyVGrid(columns: Self.twoColumns, alignment: .leading, spacing: 16) {
                        metricSkeleton
                        metricSkeleton
                    }
                }

                // Card rows.
                VStack(alignment: .leading, spacing: 12) {
                    SkeletonBlock(width: 120, height: 12)
                    VStack(spacing: 18) {
                        ForEach(0..<3, id: \.self) { _ in cardRowSkeleton }
                    }
                }
            }
            .padding(.horizontal, AppTheme.outerPadding)
            .padding(.vertical, 20)
        }
        .accessibilityElement()
        .accessibilityLabel("Loading your dashboard")
        .accessibilityIdentifier("spike.skeleton")
    }

    private static let twoColumns = [
        GridItem(.flexible(), alignment: .leading),
        GridItem(.flexible(), alignment: .leading)
    ]

    private var metricSkeleton: some View {
        VStack(alignment: .leading, spacing: 8) {
            SkeletonBlock(width: 60, height: 10)
            SkeletonBlock(width: 80, height: 18)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(AppTheme.cardPadding)
        .background(
            RoundedRectangle(cornerRadius: AppTheme.compactCornerRadius, style: .continuous)
                .stroke(AppTheme.subtleLineColor, lineWidth: 1)
        )
    }

    private func cardSkeleton(lines: Int) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            SkeletonBlock(width: 90, height: 10)
            SkeletonBlock(width: 70, height: 30, cornerRadius: 8)
            ForEach(0..<lines, id: \.self) { _ in
                SkeletonBlock(height: 10)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(AppTheme.cardPadding)
        .background(
            RoundedRectangle(cornerRadius: AppTheme.compactCornerRadius, style: .continuous)
                .stroke(AppTheme.subtleLineColor, lineWidth: 1)
        )
    }

    private var cardRowSkeleton: some View {
        HStack(alignment: .top, spacing: 12) {
            VStack(alignment: .leading, spacing: 6) {
                SkeletonBlock(width: 140, height: 14)
                SkeletonBlock(width: 90, height: 10)
            }
            Spacer(minLength: 12)
            VStack(alignment: .trailing, spacing: 6) {
                SkeletonBlock(width: 70, height: 14)
                SkeletonBlock(width: 50, height: 10)
            }
        }
    }
}
