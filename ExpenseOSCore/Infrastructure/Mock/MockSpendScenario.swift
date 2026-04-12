import Foundation

public enum MockSpendScenario {
    public static func previewSnapshot() -> SpendSnapshot {
        let now = Date.now

        let institutions = [
            ConnectedInstitution(
                id: "fio",
                displayName: "Fio banka",
                issuerName: "Fio banka, a.s.",
                provider: .psd2,
                syncState: .live,
                lastSuccessfulRefresh: now.addingTimeInterval(-120),
                accounts: [
                    ConnectedAccount(
                        id: "fio-checking",
                        displayName: "Běžný účet",
                        kind: .checkingAccount,
                        currentBalance: money("42360.00"),
                        statementBalance: nil,
                        minimumDue: nil,
                        dueDate: nil,
                        creditLimit: nil,
                        updatedAt: now.addingTimeInterval(-120),
                        currencyCode: "CZK"
                    ),
                    ConnectedAccount(
                        id: "fio-debit",
                        displayName: "Debetní karta",
                        kind: .debitCard,
                        currentBalance: money("42360.00"),
                        statementBalance: nil,
                        minimumDue: nil,
                        dueDate: nil,
                        creditLimit: nil,
                        updatedAt: now.addingTimeInterval(-120),
                        currencyCode: "CZK"
                    )
                ],
                currencyCode: "CZK"
            ),
            ConnectedInstitution(
                id: "kb",
                displayName: "Komerční banka",
                issuerName: "Komerční banka, a.s.",
                provider: .psd2,
                syncState: .live,
                lastSuccessfulRefresh: now.addingTimeInterval(-300),
                accounts: [
                    ConnectedAccount(
                        id: "kb-checking",
                        displayName: "Osobní účet",
                        kind: .checkingAccount,
                        currentBalance: money("18920.50"),
                        statementBalance: nil,
                        minimumDue: nil,
                        dueDate: nil,
                        creditLimit: nil,
                        updatedAt: now.addingTimeInterval(-300),
                        currencyCode: "CZK"
                    )
                ],
                currencyCode: "CZK"
            )
        ]

        let categories = [
            CategoryBreakdown(
                id: "groceries",
                label: "Groceries",
                total: money("12233.50"),
                transactionCount: 11,
                percentage: 43
            ),
            CategoryBreakdown(
                id: "housing",
                label: "Housing",
                total: money("9957.50"),
                transactionCount: 3,
                percentage: 35
            ),
            CategoryBreakdown(
                id: "transport",
                label: "Transport",
                total: money("3414.00"),
                transactionCount: 6,
                percentage: 12
            ),
            CategoryBreakdown(
                id: "entertainment",
                label: "Entertainment",
                total: money("1422.50"),
                transactionCount: 3,
                percentage: 5
            ),
            CategoryBreakdown(
                id: "other",
                label: "Other",
                total: money("1422.50"),
                transactionCount: 2,
                percentage: 5
            )
        ]

        let periodStart = calendar.date(byAdding: .day, value: -30, to: now) ?? now

        return SpendProjection.snapshot(
            from: institutions,
            categories: categories,
            totalSpent: money("28450.00"),
            dailyAverage: money("948.00"),
            velocityTrend: .stable,
            transactionCount: 25,
            periodStart: periodStart,
            periodEnd: now,
            currencyCode: "CZK",
            generatedAt: now
        )
    }

    private static let calendar = Calendar.current

    private static func money(_ value: String) -> Decimal {
        Decimal(string: value) ?? .zero
    }
}
