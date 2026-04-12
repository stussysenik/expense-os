import Foundation

public enum SpendProjection {
    public static func snapshot(
        from institutions: [ConnectedInstitution],
        categories: [CategoryBreakdown],
        totalSpent: Decimal,
        dailyAverage: Decimal,
        velocityTrend: VelocityTrend,
        transactionCount: Int,
        periodStart: Date,
        periodEnd: Date,
        currencyCode: String = "CZK",
        generatedAt: Date = .now,
        calendar: Calendar = .current
    ) -> SpendSnapshot {
        let accounts = institutions.flatMap(\.accounts)
        let freshness = makeFreshness(for: institutions, generatedAt: generatedAt)

        let rollup = SpendRollup(
            currencyCode: currencyCode,
            totalSpent: totalSpent,
            periodStart: periodStart,
            periodEnd: periodEnd,
            dailyAverage: dailyAverage,
            velocityTrend: velocityTrend,
            institutionCount: institutions.count,
            accountCount: accounts.count,
            transactionCount: transactionCount
        )

        return SpendSnapshot(
            generatedAt: generatedAt,
            rollup: rollup,
            freshness: freshness,
            institutions: institutions,
            categories: categories
        )
    }

    private static func makeFreshness(
        for institutions: [ConnectedInstitution],
        generatedAt: Date
    ) -> DataFreshness {
        let refreshDates = institutions.map(\.lastSuccessfulRefresh)
        let oldestSync = refreshDates.min()
        let newestSync = refreshDates.max()
        let attentionCount = institutions.filter { $0.syncState.requiresAttention }.count

        let status: FreshnessStatus
        if attentionCount > 0 {
            status = .stale
        } else if let oldestSync {
            let ageInSeconds = generatedAt.timeIntervalSince(oldestSync)

            switch ageInSeconds {
            case ..<900:
                status = .live
            case ..<7200:
                status = .recent
            case ..<21600:
                status = .delayed
            default:
                status = .stale
            }
        } else {
            status = .stale
        }

        return DataFreshness(
            status: status,
            oldestInstitutionSync: oldestSync,
            newestInstitutionSync: newestSync,
            institutionsNeedingAttention: attentionCount
        )
    }
}
