import Foundation

public struct ScoreComponent: Codable, Equatable, Sendable, Identifiable {
    public let id: String
    public let label: String
    public let weight: Double
    public let value: Double
    public let impact: ScoreImpact
    public let detail: String

    public init(
        id: String,
        label: String,
        weight: Double,
        value: Double,
        impact: ScoreImpact,
        detail: String
    ) {
        self.id = id
        self.label = label
        self.weight = weight
        self.value = value
        self.impact = impact
        self.detail = detail
    }
}
