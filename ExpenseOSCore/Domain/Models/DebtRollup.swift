import Foundation

public struct DebtRollup: Codable, Equatable, Sendable {
    public let currencyCode: String
    public let totalOwed: Decimal
    public let dueWithinSevenDays: Decimal
    public let dueWithinThirtyDays: Decimal
    public let nextDueDate: Date?
    public let institutionCount: Int
    public let accountCount: Int

    public init(
        currencyCode: String,
        totalOwed: Decimal,
        dueWithinSevenDays: Decimal,
        dueWithinThirtyDays: Decimal,
        nextDueDate: Date?,
        institutionCount: Int,
        accountCount: Int
    ) {
        self.currencyCode = currencyCode
        self.totalOwed = totalOwed
        self.dueWithinSevenDays = dueWithinSevenDays
        self.dueWithinThirtyDays = dueWithinThirtyDays
        self.nextDueDate = nextDueDate
        self.institutionCount = institutionCount
        self.accountCount = accountCount
    }
}
