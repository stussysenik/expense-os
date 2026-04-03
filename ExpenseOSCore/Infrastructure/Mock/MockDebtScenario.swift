import Foundation

public enum MockDebtScenario {
    public static func snapshot(step: Int, generatedAt: Date) -> DebtSnapshot {
        DebtProjection.snapshot(
            from: institutions(step: step, now: generatedAt),
            generatedAt: generatedAt
        )
    }

    public static func previewSnapshot() -> DebtSnapshot {
        snapshot(step: 1, generatedAt: .now)
    }

    private static func institutions(step: Int, now: Date) -> [ConnectedInstitution] {
        [
            ConnectedInstitution(
                id: "amex",
                displayName: "American Express",
                issuerName: "Gold Card",
                provider: .plaid,
                syncState: .live,
                lastSuccessfulRefresh: now.addingTimeInterval(-Double(90 + (step % 3) * 40)),
                accounts: [
                    ConnectedAccount(
                        id: "amex-gold",
                        displayName: "Dining + travel",
                        kind: .chargeCard,
                        currentBalance: money("2481.20") + delta(step, values: ["0.00", "41.77", "-126.10", "58.33"]),
                        statementBalance: money("2264.12"),
                        minimumDue: money("120.00"),
                        dueDate: calendar.date(byAdding: .day, value: 4, to: now),
                        creditLimit: nil,
                        updatedAt: now.addingTimeInterval(-75)
                    )
                ]
            ),
            ConnectedInstitution(
                id: "bofa",
                displayName: "Bank of America",
                issuerName: "Travel Rewards",
                provider: .plaid,
                syncState: step.isMultiple(of: 5) ? .background : .live,
                lastSuccessfulRefresh: now.addingTimeInterval(-Double(420 + (step % 2) * 120)),
                accounts: [
                    ConnectedAccount(
                        id: "bofa-travel",
                        displayName: "Everyday spend",
                        kind: .creditCard,
                        currentBalance: money("1362.17") + delta(step, values: ["0.00", "-88.42", "21.55", "66.10"]),
                        statementBalance: money("1440.22"),
                        minimumDue: money("45.00"),
                        dueDate: calendar.date(byAdding: .day, value: 12, to: now),
                        creditLimit: money("8000.00"),
                        updatedAt: now.addingTimeInterval(-300)
                    )
                ]
            ),
            ConnectedInstitution(
                id: "bilt",
                displayName: "Bilt",
                issuerName: "Bilt Mastercard",
                provider: .plaid,
                syncState: step.isMultiple(of: 6) ? .stale : .live,
                lastSuccessfulRefresh: now.addingTimeInterval(-Double(780 + (step % 4) * 120)),
                accounts: [
                    ConnectedAccount(
                        id: "bilt-card",
                        displayName: "Rent + neighborhood",
                        kind: .creditCard,
                        currentBalance: money("934.92") + delta(step, values: ["0.00", "33.19", "74.10", "-52.66"]),
                        statementBalance: money("901.73"),
                        minimumDue: money("35.00"),
                        dueDate: calendar.date(byAdding: .day, value: 18, to: now),
                        creditLimit: money("5500.00"),
                        updatedAt: now.addingTimeInterval(-640)
                    )
                ]
            )
        ]
    }

    private static let calendar = Calendar.current

    private static func money(_ value: String) -> Decimal {
        Decimal(string: value) ?? .zero
    }

    private static func delta(_ step: Int, values: [String]) -> Decimal {
        money(values[step % values.count])
    }
}
