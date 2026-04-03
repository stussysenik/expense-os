import Foundation

public enum ScoreFactory {
    public static func makeScores(
        institutions: [ConnectedInstitution],
        rollup: DebtRollup,
        freshness: DataFreshness,
        generatedAt: Date
    ) -> [FinancialScore] {
        [
            makeDebtPressureScore(
                institutions: institutions,
                rollup: rollup,
                freshness: freshness,
                generatedAt: generatedAt
            ),
            unavailableScore(
                kind: .bureauFICO,
                source: "Bureau-authorized provider",
                scaleMin: 300,
                scaleMax: 850,
                direction: .higherIsBetter,
                summary: "FICO is a bureau score family and should never be guessed from linked balances.",
                detail: "To surface a real FICO Score you need a bureau-authorized provider or direct consumer permission flow. Bank aggregation alone is not enough.",
                differences: [
                    "FICO uses bureau credit report data rather than only live card balances.",
                    "A lender can use a different FICO version from the one shown to the consumer."
                ],
                status: .needsProvider
            ),
            unavailableScore(
                kind: .bureauVantageScore,
                source: "Bureau-authorized provider",
                scaleMin: 300,
                scaleMax: 850,
                direction: .higherIsBetter,
                summary: "VantageScore is a separate bureau model family and should stay labeled separately from FICO.",
                detail: "This also requires bureau data. It cannot be reconstructed faithfully from bank login data alone.",
                differences: [
                    "VantageScore and FICO are not interchangeable even when the scale looks similar.",
                    "VantageScore can behave differently on thinner files and newer trade lines."
                ],
                status: .needsProvider
            ),
            unavailableScore(
                kind: .cashflowRisk,
                source: "Bank-data underwriting model",
                scaleMin: 0,
                scaleMax: 100,
                direction: .higherIsWorse,
                summary: "Cash-flow risk is a separate bank-data score family built from transactions and liquidity patterns.",
                detail: "This becomes meaningful only after transaction ingestion, recurring-income detection, and cash-flow classification are implemented.",
                differences: [
                    "Cash-flow risk is useful for debt management and underwriting, but it is not a bureau credit score.",
                    "This family depends on transaction history rather than bureau tradelines."
                ],
                status: .insufficientData
            )
        ]
    }

    private static func makeDebtPressureScore(
        institutions: [ConnectedInstitution],
        rollup: DebtRollup,
        freshness: DataFreshness,
        generatedAt: Date
    ) -> FinancialScore {
        let accounts = institutions.flatMap(\.accounts)
        let utilizationRatios = accounts.compactMap(\.utilizationRatio)
        let averageUtilization = utilizationRatios.isEmpty ? 0 : utilizationRatios.reduce(0, +) / Double(utilizationRatios.count)
        let utilizationPressure = clamp(averageUtilization * 140, min: 0, max: 100)

        let totalOwed = decimalToDouble(rollup.totalOwed)
        let dueWithinThirty = decimalToDouble(rollup.dueWithinThirtyDays)
        let nearTermPressure = clamp((dueWithinThirty / max(totalOwed, 1)) * 240, min: 0, max: 100)
        let attentionPressure = institutions.isEmpty ? 0 : clamp((Double(freshness.institutionsNeedingAttention) / Double(institutions.count)) * 100, min: 0, max: 100)
        let overduePressure = accounts.contains(where: \.isOverdue) ? 100.0 : 0.0

        let weightedPressure =
            utilizationPressure * 0.4 +
            nearTermPressure * 0.25 +
            attentionPressure * 0.2 +
            overduePressure * 0.15

        return FinancialScore(
            id: .debtPressure,
            label: ScoreKind.debtPressure.displayTitle,
            source: "ExpenseOS internal model",
            value: round(weightedPressure),
            status: .available,
            updatedAt: generatedAt,
            scaleMin: 0,
            scaleMax: 100,
            direction: .higherIsWorse,
            summary: "Higher means your current debt shape is putting more pressure on the next few weeks.",
            detail: "This is not a bureau credit score. It is an internal rollup of utilization, near-term required payments, stale connection state, and overdue behavior.",
            differences: [
                "Unlike FICO and VantageScore, this uses connected balances and due obligations instead of bureau-only data.",
                "This score is designed for debt management and cash pressure rather than lender underwriting."
            ],
            components: [
                component(
                    id: "utilization",
                    label: "Revolving utilization",
                    weight: 0.4,
                    value: utilizationPressure,
                    impact: utilizationPressure > 60 ? .negative : .neutral,
                    detail: "Higher card utilization usually makes the current debt load more fragile."
                ),
                component(
                    id: "due_30d",
                    label: "Due within 30 days",
                    weight: 0.25,
                    value: nearTermPressure,
                    impact: nearTermPressure > 55 ? .negative : .neutral,
                    detail: "A high share of minimums due soon raises short-term payment pressure."
                ),
                component(
                    id: "sync_attention",
                    label: "Connection health",
                    weight: 0.2,
                    value: attentionPressure,
                    impact: attentionPressure > 0 ? .negative : .positive,
                    detail: "If institutions are stale or need reconnecting, the total is less trustworthy."
                ),
                component(
                    id: "overdue",
                    label: "Overdue accounts",
                    weight: 0.15,
                    value: overduePressure,
                    impact: overduePressure > 0 ? .negative : .positive,
                    detail: "Overdue obligations are treated as the strongest warning sign."
                )
            ]
        )
    }

    private static func unavailableScore(
        kind: ScoreKind,
        source: String,
        scaleMin: Double,
        scaleMax: Double,
        direction: ScoreDirection,
        summary: String,
        detail: String,
        differences: [String],
        status: ScoreStatus
    ) -> FinancialScore {
        FinancialScore(
            id: kind,
            label: kind.displayTitle,
            source: source,
            value: nil,
            status: status,
            updatedAt: nil,
            scaleMin: scaleMin,
            scaleMax: scaleMax,
            direction: direction,
            summary: summary,
            detail: detail,
            differences: differences,
            components: []
        )
    }

    private static func component(
        id: String,
        label: String,
        weight: Double,
        value: Double,
        impact: ScoreImpact,
        detail: String
    ) -> ScoreComponent {
        ScoreComponent(
            id: id,
            label: label,
            weight: weight,
            value: round(value),
            impact: impact,
            detail: detail
        )
    }

    private static func decimalToDouble(_ value: Decimal) -> Double {
        NSDecimalNumber(decimal: value).doubleValue
    }

    private static func clamp(_ value: Double, min: Double, max: Double) -> Double {
        Swift.min(Swift.max(value, min), max)
    }

    private static func round(_ value: Double) -> Double {
        (value * 100).rounded() / 100
    }
}
