import XCTest

/// «Сегодня» uses the basic card for the current month.
final class TodayFinanceUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    func testEmptyFinanceCardsUseThePageWidth() {
        let app = XCUIApplication()
        app.launchArguments = ["-ryadom-ui-testing", "-AppleLanguages", "(es)"]
        app.launch()

        let card = app.descendants(matching: .any)["finance-overview-card"].firstMatch
        let today = app.buttons["today-money"]
        XCTAssertTrue(today.waitForExistence(timeout: UIWait.launch))
        let pageWidth = min(app.windows.firstMatch.frame.width - 44, 560)
        XCTAssertGreaterThanOrEqual(card.frame.width, pageWidth - 2)

        today.tap()
        XCTAssertTrue(app.staticTexts["expense-period-date"].waitForExistence(timeout: UIWait.launch))
        XCTAssertGreaterThanOrEqual(card.frame.width, pageWidth - 2)
    }

    func testTodayCardShowsCurrentMonthAndOpensFinance() {
        let app = XCUIApplication()
        app.launchArguments = ["-ryadom-ui-testing", "-ryadom-ui-sample", "-AppleLanguages", "(ru)"]
        app.launch()

        let summary = app.buttons["today-money"]
        XCTAssertTrue(summary.waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["quick-expense"].exists)
        XCTAssertTrue(app.buttons["open-inbox"].exists)
        XCTAssertFalse(app.buttons["expense-period-previous"].exists)
        XCTAssertFalse(app.buttons["expense-period-next"].exists)
        XCTAssertFalse(app.buttons["toggle-expense-categories"].exists)
        let budget = app.buttons["edit-budget"]
        XCTAssertTrue(budget.exists)
        XCTAssertTrue((budget.value as? String ?? "").contains("600"))
        let spent = app.descendants(matching: .any)
            .matching(NSPredicate(format: "label CONTAINS %@ AND label CONTAINS %@", "Потрачено", "277")).firstMatch
        XCTAssertTrue(spent.exists)
        keep(app, "1-today")

        // Leave «Финансы» on the previous month and return via the month link.
        app.tabBars.buttons.element(boundBy: 1).tap()
        let period = app.staticTexts["expense-period-date"]
        XCTAssertTrue(period.waitForExistence(timeout: 5))
        let thisMonth = period.label
        app.buttons["expense-period-previous"].tap()
        XCTAssertNotEqual(period.label, thisMonth)
        app.tabBars.buttons.element(boundBy: 0).tap()
        XCTAssertTrue(summary.waitForExistence(timeout: 5))
        XCTAssertEqual(summary.label, thisMonth)
        summary.tap()
        XCTAssertTrue(period.waitForExistence(timeout: 5))
        XCTAssertEqual(period.label, thisMonth)
        keep(app, "2-finance-month")

        app.tabBars.buttons.element(boundBy: 0).tap()
        budget.tap()
        XCTAssertTrue(app.textFields["budget-amount"].waitForExistence(timeout: 5), "The budget is changed right from «Сегодня»")
        keep(app, "3-budget")
    }

    private func keep(_ app: XCUIApplication, _ name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
