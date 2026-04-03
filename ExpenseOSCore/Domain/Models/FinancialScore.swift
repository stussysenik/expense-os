import Foundation

public struct FinancialScore: Codable, Equatable, Sendable, Identifiable {
    public let id: ScoreKind
    public let label: String
    public let source: String
    public let value: Double?
    public let status: ScoreStatus
    public let updatedAt: Date?
    public let scaleMin: Double
    public let scaleMax: Double
    public let direction: ScoreDirection
    public let summary: String
    public let detail: String
    public let differences: [String]
    public let components: [ScoreComponent]

    public init(
        id: ScoreKind,
        label: String,
        source: String,
        value: Double?,
        status: ScoreStatus,
        updatedAt: Date?,
        scaleMin: Double,
        scaleMax: Double,
        direction: ScoreDirection,
        summary: String,
        detail: String,
        differences: [String],
        components: [ScoreComponent]
    ) {
        self.id = id
        self.label = label
        self.source = source
        self.value = value
        self.status = status
        self.updatedAt = updatedAt
        self.scaleMin = scaleMin
        self.scaleMax = scaleMax
        self.direction = direction
        self.summary = summary
        self.detail = detail
        self.differences = differences
        self.components = components
    }

    public var scaleDescription: String {
        "\(Int(scaleMin))-\(Int(scaleMax))"
    }
}
