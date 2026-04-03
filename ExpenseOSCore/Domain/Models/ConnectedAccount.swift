import Foundation

public struct ConnectedAccount: Identifiable, Codable, Equatable, Sendable {
    public let id: String
    public let displayName: String
    public let kind: AccountKind
    public let currentBalance: Decimal
    public let statementBalance: Decimal?
    public let minimumDue: Decimal?
    public let dueDate: Date?
    public let creditLimit: Decimal?
    public let updatedAt: Date
    public let currencyCode: String
    public let isOverdue: Bool

    public init(
        id: String,
        displayName: String,
        kind: AccountKind,
        currentBalance: Decimal,
        statementBalance: Decimal?,
        minimumDue: Decimal?,
        dueDate: Date?,
        creditLimit: Decimal?,
        updatedAt: Date,
        currencyCode: String = "USD",
        isOverdue: Bool = false
    ) {
        self.id = id
        self.displayName = displayName
        self.kind = kind
        self.currentBalance = currentBalance
        self.statementBalance = statementBalance
        self.minimumDue = minimumDue
        self.dueDate = dueDate
        self.creditLimit = creditLimit
        self.updatedAt = updatedAt
        self.currencyCode = currencyCode
        self.isOverdue = isOverdue
    }

    public var utilizationRatio: Double? {
        guard let creditLimit, creditLimit > 0 else {
            return nil
        }

        let balance = NSDecimalNumber(decimal: currentBalance).doubleValue
        let limit = NSDecimalNumber(decimal: creditLimit).doubleValue
        return balance / limit
    }
}
