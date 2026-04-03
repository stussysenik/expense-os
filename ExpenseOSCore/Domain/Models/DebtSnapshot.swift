import Foundation

public struct DebtSnapshot: Codable, Equatable, Sendable {
    public let generatedAt: Date
    public let rollup: DebtRollup
    public let freshness: DataFreshness
    public let institutions: [ConnectedInstitution]
    public let scores: [FinancialScore]

    public init(
        generatedAt: Date,
        rollup: DebtRollup,
        freshness: DataFreshness,
        institutions: [ConnectedInstitution],
        scores: [FinancialScore]
    ) {
        self.generatedAt = generatedAt
        self.rollup = rollup
        self.freshness = freshness
        self.institutions = institutions
        self.scores = scores
    }

    enum CodingKeys: String, CodingKey {
        case generatedAt
        case rollup
        case freshness
        case institutions
        case scores
    }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        generatedAt = try container.decode(Date.self, forKey: .generatedAt)
        rollup = try container.decode(DebtRollup.self, forKey: .rollup)
        freshness = try container.decode(DataFreshness.self, forKey: .freshness)
        institutions = try container.decode([ConnectedInstitution].self, forKey: .institutions)
        scores = try container.decodeIfPresent([FinancialScore].self, forKey: .scores) ?? []
    }
}
