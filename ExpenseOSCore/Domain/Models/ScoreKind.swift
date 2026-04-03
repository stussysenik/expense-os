import Foundation

public enum ScoreKind: String, Codable, Equatable, Sendable {
    case debtPressure
    case bureauFICO
    case bureauVantageScore
    case cashflowRisk

    public var displayTitle: String {
        switch self {
        case .debtPressure:
            "Debt Pressure Score"
        case .bureauFICO:
            "FICO Score"
        case .bureauVantageScore:
            "VantageScore"
        case .cashflowRisk:
            "Cash-Flow Risk"
        }
    }
}
