import Foundation

public enum AccountKind: String, Codable, Equatable, Sendable {
    case chargeCard
    case creditCard
    case lineOfCredit
    case loan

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
        }
    }
}
