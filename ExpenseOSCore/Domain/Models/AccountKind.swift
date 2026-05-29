import Foundation

public enum AccountKind: String, Codable, Equatable, Sendable {
    case chargeCard
    case creditCard
    case lineOfCredit
    case loan
    case debitCard
    case checkingAccount

    public var displayTitle: String {
        switch self {
        case .chargeCard:
            "Charge card"
        case .creditCard:
            "Credit card"
        case .lineOfCredit:
            "Line of credit"
        case .loan:
            "Loan"
        case .debitCard:
            "Debit card"
        case .checkingAccount:
            "Checking account"
        }
    }
}
