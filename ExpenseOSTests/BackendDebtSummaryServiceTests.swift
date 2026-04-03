import XCTest
@testable import ExpenseOSCore

final class BackendDebtSummaryServiceTests: XCTestCase {
    func testBackendConfigurationIsEnabledOnlyWhenExplicitlyRequested() {
        let disabled = AppConfig.backendConfiguration(environment: [:])
        XCTAssertNil(disabled)

        let enabled = AppConfig.backendConfiguration(environment: [
            "EXPENSEOS_BACKEND_MODE": "live",
            "EXPENSEOS_API_BASE_URL": "https://backend.example.com",
            "EXPENSEOS_BACKEND_USER_ID": "user-123",
            "EXPENSEOS_BACKEND_POLL_INTERVAL_SECONDS": "30"
        ])

        XCTAssertEqual(enabled?.baseURL.absoluteString, "https://backend.example.com")
        XCTAssertEqual(enabled?.userID, "user-123")
        XCTAssertEqual(enabled?.pollInterval, 30)
    }

    func testBackendConfigurationCanBeEnabledFromLaunchArguments() {
        let enabled = AppConfig.backendConfiguration(
            environment: [:],
            arguments: [
                "ExpenseOS",
                "-ExpenseOSBackendMode", "live",
                "-ExpenseOSAPIBaseURL", "http://127.0.0.1:3000",
                "-ExpenseOSBackendUserID", "sim-user",
                "-ExpenseOSBackendPollIntervalSeconds", "45"
            ]
        )

        XCTAssertEqual(enabled?.baseURL.absoluteString, "http://127.0.0.1:3000")
        XCTAssertEqual(enabled?.userID, "sim-user")
        XCTAssertEqual(enabled?.pollInterval, 45)
    }

    func testBackendConfigurationFallsBackToUserDefaults() {
        let suiteName = "ExpenseOSTests.AppConfig.\(UUID().uuidString)"
        guard let defaults = UserDefaults(suiteName: suiteName) else {
            XCTFail("Expected isolated defaults suite")
            return
        }
        defaults.set("live", forKey: "expenseos.backend.mode")
        defaults.set("http://127.0.0.1:3000", forKey: "expenseos.api-base-url")
        defaults.set("defaults-user", forKey: "expenseos.backend.user-id")
        defaults.set("90", forKey: "expenseos.backend.poll-interval-seconds")

        let enabled = AppConfig.backendConfiguration(
            environment: [:],
            arguments: ["ExpenseOS"],
            userDefaults: defaults
        )

        XCTAssertEqual(enabled?.baseURL.absoluteString, "http://127.0.0.1:3000")
        XCTAssertEqual(enabled?.userID, "defaults-user")
        XCTAssertEqual(enabled?.pollInterval, 90)
    }

    func testBackendSnapshotMapperDecodesLiveSnapshotShape() throws {
        let payload = """
        {
          "userId": "demo-user",
          "generatedAt": "2026-04-03T12:00:00.000Z",
          "rollup": {
            "currencyCode": "USD",
            "totalOwedNow": 4778.29,
            "dueWithinSevenDays": 120,
            "dueWithinThirtyDays": 200,
            "nextDueDate": "2026-04-08T00:00:00.000Z",
            "institutionCount": 2,
            "accountCount": 3
          },
          "freshness": {
            "status": "live",
            "oldestInstitutionSync": "2026-04-03T11:58:30.000Z",
            "newestInstitutionSync": "2026-04-03T11:59:30.000Z",
            "institutionsNeedingAttention": 0
          },
          "institutions": [
            {
              "id": "plaid-amex",
              "displayName": "American Express",
              "issuerName": "American Express",
              "provider": "plaid",
              "syncState": "live",
              "lastSuccessfulRefresh": "2026-04-03T11:59:30.000Z",
              "currencyCode": "USD",
              "accounts": [
                {
                  "id": "amex-1",
                  "displayName": "Amex Gold",
                  "kind": "credit_card",
                  "currentBalance": 2450.19,
                  "statementBalance": 2400.19,
                  "minimumDue": 120,
                  "dueDate": "2026-04-08T00:00:00.000Z",
                  "creditLimit": 8000,
                  "updatedAt": "2026-04-03T11:59:30.000Z",
                  "currencyCode": "USD",
                  "overdue": false
                }
              ]
            }
          ],
          "scores": [
            {
              "kind": "debt_pressure",
              "label": "Debt Pressure Score",
              "source": "ExpenseOS internal model",
              "value": 41,
              "status": "available",
              "updatedAt": "2026-04-03T12:00:00.000Z",
              "scaleMin": 0,
              "scaleMax": 100,
              "direction": "higher_is_worse",
              "summary": "summary",
              "detail": "detail",
              "differences": [],
              "components": []
            }
          ]
        }
        """

        let snapshot = try BackendSnapshotMapper.decodeSnapshot(from: Data(payload.utf8))

        XCTAssertEqual(snapshot.rollup.totalOwed, Decimal(string: "4778.29"))
        XCTAssertEqual(snapshot.rollup.dueWithinSevenDays, Decimal(string: "120"))
        XCTAssertEqual(snapshot.institutions.first?.provider, .plaid)
        XCTAssertEqual(snapshot.institutions.first?.accounts.first?.kind, .creditCard)
        XCTAssertEqual(snapshot.scores.first?.id, .debtPressure)
        XCTAssertEqual(snapshot.scores.first?.status, .available)
    }
}
