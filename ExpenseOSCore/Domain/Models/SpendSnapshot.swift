import Foundation

public struct SpendSnapshot: Codable, Equatable, Sendable {
    public let generatedAt: Date
    public let rollup: SpendRollup
    public let freshness: DataFreshness
    public let institutions: [ConnectedInstitution]
    public let categories: [CategoryBreakdown]

    public init(
        generatedAt: Date,
        rollup: SpendRollup,
        freshness: DataFreshness,
        institutions: [ConnectedInstitution],
        categories: [CategoryBreakdown]
    ) {
        self.generatedAt = generatedAt
        self.rollup = rollup
        self.freshness = freshness
        self.institutions = institutions
        self.categories = categories
    }
}
