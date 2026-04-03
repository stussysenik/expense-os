import XCTest

final class DashboardLedgerUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    func testDashboardShowsExactDebtLedgerBreakdown() {
        let app = XCUIApplication()
        app.launch()

        XCTAssertTrue(app.staticTexts["Total owed now"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts[formattedCurrency("4778.29")].waitForExistence(timeout: 2))
        XCTAssertTrue(app.staticTexts["Gold Card"].waitForExistence(timeout: 2))
        XCTAssertTrue(app.staticTexts["American Express"].waitForExistence(timeout: 2))
        XCTAssertTrue(app.staticTexts["Dining + travel"].waitForExistence(timeout: 2))
        XCTAssertTrue(app.staticTexts[formattedCurrency("2264.12")].waitForExistence(timeout: 2))
        XCTAssertTrue(app.staticTexts[formattedCurrency("120")].waitForExistence(timeout: 2))
        XCTAssertTrue(app.staticTexts[formattedDate(daysFromNow: 4)].waitForExistence(timeout: 2))

        swipeUntilVisible("Travel Rewards", in: app)
        XCTAssertTrue(app.staticTexts["Travel Rewards"].exists)
        XCTAssertTrue(app.staticTexts["Bank of America"].exists)

        swipeUntilVisible("Bilt Mastercard", in: app)
        XCTAssertTrue(app.staticTexts["Bilt Mastercard"].exists)
        XCTAssertTrue(app.staticTexts["Bilt"].exists)
        XCTAssertTrue(app.staticTexts["Scores"].exists)
    }

    private func swipeUntilVisible(_ text: String, in app: XCUIApplication, maxSwipes: Int = 6) {
        guard !app.staticTexts[text].exists else {
            return
        }

        for _ in 0..<maxSwipes {
            app.swipeUp()

            if app.staticTexts[text].exists {
                return
            }
        }
    }

    private func formattedCurrency(_ value: String) -> String {
        guard let decimal = Decimal(string: value) else {
            return value
        }

        return decimal.formatted(.currency(code: "USD"))
    }

    private func formattedDate(daysFromNow: Int) -> String {
        let date = Calendar.current.date(byAdding: .day, value: daysFromNow, to: Date()) ?? Date()
        return date.formatted(.dateTime.month(.abbreviated).day().year())
    }
}
