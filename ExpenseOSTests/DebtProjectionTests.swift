import XCTest
@testable import ExpenseOSCore

final class DebtProjectionTests: XCTestCase {
    func testProjectionAggregatesOwedAndUpcomingMinimums() {
        let now = Date(timeIntervalSince1970: 1_000_000)
        let institutions = [
            ConnectedInstitution(
                id: "one",
                displayName: "Issuer One",
                issuerName: "Card One",
                provider: .plaid,
                syncState: .live,
                lastSuccessfulRefresh: now.addingTimeInterval(-120),
                accounts: [
                    ConnectedAccount(
                        id: "a",
                        displayName: "Card A",
                        kind: .creditCard,
                        currentBalance: Decimal(string: "1000.50") ?? .zero,
                        statementBalance: nil,
                        minimumDue: Decimal(string: "45.00") ?? .zero,
                        dueDate: Calendar.current.date(byAdding: .day, value: 5, to: now),
                        creditLimit: Decimal(string: "5000") ?? .zero,
                        updatedAt: now
                    )
                ]
            ),
            ConnectedInstitution(
                id: "two",
                displayName: "Issuer Two",
                issuerName: "Card Two",
                provider: .plaid,
                syncState: .live,
                lastSuccessfulRefresh: now.addingTimeInterval(-400),
                accounts: [
                    ConnectedAccount(
                        id: "b",
                        displayName: "Card B",
                        kind: .creditCard,
                        currentBalance: Decimal(string: "222.10") ?? .zero,
                        statementBalance: nil,
                        minimumDue: Decimal(string: "20.00") ?? .zero,
                        dueDate: Calendar.current.date(byAdding: .day, value: 20, to: now),
                        creditLimit: Decimal(string: "1000") ?? .zero,
                        updatedAt: now
                    )
                ]
            )
        ]

        let snapshot = DebtProjection.snapshot(from: institutions, generatedAt: now)

        XCTAssertEqual(snapshot.rollup.totalOwed, Decimal(string: "1222.60"))
        XCTAssertEqual(snapshot.rollup.dueWithinSevenDays, Decimal(string: "45.00"))
        XCTAssertEqual(snapshot.rollup.dueWithinThirtyDays, Decimal(string: "65.00"))
        XCTAssertEqual(snapshot.rollup.institutionCount, 2)
        XCTAssertEqual(snapshot.rollup.accountCount, 2)
        XCTAssertEqual(snapshot.scores.count, 4)
        XCTAssertEqual(snapshot.scores.first?.id, .debtPressure)
    }

    func testSnapshotDecodesWhenOlderCacheDoesNotContainScores() throws {
        let payload = """
        {
          "generatedAt": 765136800,
          "rollup": {
            "currencyCode": "USD",
            "totalOwed": 1200,
            "dueWithinSevenDays": 75,
            "dueWithinThirtyDays": 120,
            "nextDueDate": 765266400,
            "institutionCount": 1,
            "accountCount": 1
          },
          "freshness": {
            "status": "recent",
            "oldestInstitutionSync": 765136500,
            "newestInstitutionSync": 765136500,
            "institutionsNeedingAttention": 0
          },
          "institutions": []
        }
        """

        let snapshot = try JSONDecoder().decode(DebtSnapshot.self, from: Data(payload.utf8))

        XCTAssertEqual(snapshot.scores, [])
        XCTAssertEqual(snapshot.rollup.totalOwed, Decimal(1200))
    }

    func testProjectionMarksSnapshotStaleWhenInstitutionNeedsAttention() {
        let now = Date(timeIntervalSince1970: 1_500_000)
        let institution = ConnectedInstitution(
            id: "one",
            displayName: "Issuer One",
            issuerName: "Card One",
            provider: .plaid,
            syncState: .reauthRequired,
            lastSuccessfulRefresh: now.addingTimeInterval(-100),
            accounts: [
                ConnectedAccount(
                    id: "a",
                    displayName: "Card A",
                    kind: .creditCard,
                    currentBalance: Decimal(string: "500") ?? .zero,
                    statementBalance: nil,
                    minimumDue: Decimal(string: "25") ?? .zero,
                    dueDate: Calendar.current.date(byAdding: .day, value: 3, to: now),
                    creditLimit: Decimal(string: "1000") ?? .zero,
                    updatedAt: now
                )
            ]
        )

        let snapshot = DebtProjection.snapshot(from: [institution], generatedAt: now)

        XCTAssertEqual(snapshot.freshness.status, .stale)
        XCTAssertEqual(snapshot.freshness.institutionsNeedingAttention, 1)
    }
}
