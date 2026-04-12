import Foundation

public struct CategoryBreakdown: Identifiable, Codable, Equatable, Sendable {
    public let id: String
    public let label: String
    public let total: Decimal
    public let transactionCount: Int
    public let percentage: Double

    public init(
        id: String,
        label: String,
        total: Decimal,
        transactionCount: Int,
        percentage: Double
    ) {
        self.id = id
        self.label = label
        self.total = total
        self.transactionCount = transactionCount
        self.percentage = percentage
    }
}
