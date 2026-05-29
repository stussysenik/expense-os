import Foundation

public struct SpendRollup: Codable, Equatable, Sendable {
    public let currencyCode: String
    public let totalSpent: Decimal
    public let periodStart: Date
    public let periodEnd: Date
    public let dailyAverage: Decimal
    public let velocityTrend: VelocityTrend
    public let institutionCount: Int
    public let accountCount: Int
    public let transactionCount: Int

    public init(
        currencyCode: String,
        totalSpent: Decimal,
        periodStart: Date,
        periodEnd: Date,
        dailyAverage: Decimal,
        velocityTrend: VelocityTrend,
        institutionCount: Int,
        accountCount: Int,
        transactionCount: Int
    ) {
        self.currencyCode = currencyCode
        self.totalSpent = totalSpent
        self.periodStart = periodStart
        self.periodEnd = periodEnd
        self.dailyAverage = dailyAverage
        self.velocityTrend = velocityTrend
        self.institutionCount = institutionCount
        self.accountCount = accountCount
        self.transactionCount = transactionCount
    }
}
