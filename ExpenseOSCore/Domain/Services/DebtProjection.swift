import Foundation

public enum DebtProjection {
    public static func snapshot(
        from institutions: [ConnectedInstitution],
        generatedAt: Date = .now,
        calendar: Calendar = .current
    ) -> DebtSnapshot {
        let accounts = institutions.flatMap(\.accounts)
        let windowStart = calendar.startOfDay(for: generatedAt)
        let sevenDayCutoff = calendar.date(byAdding: .day, value: 7, to: windowStart) ?? windowStart
        let thirtyDayCutoff = calendar.date(byAdding: .day, value: 30, to: windowStart) ?? windowStart

        let totalOwed = accounts.reduce(Decimal.zero) { partialResult, account in
            partialResult + account.currentBalance
        }

        let dueWithinSevenDays = accounts.reduce(Decimal.zero) { partialResult, account in
            guard let minimumDue = account.minimumDue, let dueDate = account.dueDate else {
                return partialResult
            }

            return dueDate <= sevenDayCutoff ? partialResult + minimumDue : partialResult
        }

        let dueWithinThirtyDays = accounts.reduce(Decimal.zero) { partialResult, account in
            guard let minimumDue = account.minimumDue, let dueDate = account.dueDate else {
                return partialResult
            }

            return dueDate <= thirtyDayCutoff ? partialResult + minimumDue : partialResult
        }

        let freshness = makeFreshness(for: institutions, generatedAt: generatedAt)
        let nextDueDate = accounts.compactMap(\.dueDate).min()

        let rollup = DebtRollup(
            currencyCode: institutions.first?.currencyCode ?? "USD",
            totalOwed: totalOwed,
            dueWithinSevenDays: dueWithinSevenDays,
            dueWithinThirtyDays: dueWithinThirtyDays,
            nextDueDate: nextDueDate,
            institutionCount: institutions.count,
            accountCount: accounts.count
        )

        let scores = ScoreFactory.makeScores(
            institutions: institutions,
            rollup: rollup,
            freshness: freshness,
            generatedAt: generatedAt
        )

        return DebtSnapshot(
            generatedAt: generatedAt,
            rollup: rollup,
            freshness: freshness,
            institutions: institutions,
            scores: scores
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
