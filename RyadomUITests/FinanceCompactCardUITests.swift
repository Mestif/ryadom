import XCTest

/// «Финансы»: the card is shorter than on «Сегодня», so on an iPhone 13 Pro the first category rows show without scrolling.
/// Run on «iPhone 13 Pro Ревизия» for the screen size the owner uses; the period menu and snapshots work anywhere.
final class FinanceCompactCardUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    /// The owner's setup: «Потрачено» up front, category limits and an account card above the categories.
    func testCategoriesShowWithoutScrolling() {
        for design in ["confident", "calmBank"] {
            let app = launch(["-ryadom.design", design, "-ryadom.financeCardHeadline", "spent",
                              "-ryadom.categoryBudgets", "YES", "-ryadom-ui-account-balances"])
            openFinance(app)
            let rows = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'operation-summary-'"))
            XCTAssertTrue(rows.firstMatch.waitForExistence(timeout: 5), design)
            let bottom = bottomEdge(app)
            let shown = (0..<rows.count).filter { rows.element(boundBy: $0).frame.maxY <= bottom }.count
            keep(app, "finance-\(design)")
            XCTAssertGreaterThanOrEqual(shown, 3, "\(design): category rows above the tab bar")
            app.terminate()
        }
    }

    func testPeriodMenuSwitchesThePeriod() {
        let app = launch([])
        openFinance(app)
        let date = app.staticTexts["expense-period-date"]
        XCTAssertTrue(date.waitForExistence(timeout: 5))
        let month = date.label
        let menu = app.buttons["expense-period-menu"]
        XCTAssertTrue(menu.isHittable)
        // The menu and the date share a row.
        XCTAssertEqual(menu.frame.midY, date.frame.midY, accuracy: 6)
        menu.tap()
        let week = app.buttons["Неделя"]
        XCTAssertTrue(week.waitForExistence(timeout: 5))
        week.tap()
        XCTAssertTrue(app.buttons["expense-period-next"].waitForExistence(timeout: 5))
        XCTAssertNotEqual(date.label, month)
        keep(app, "finance-week")
    }

    /// Choosing a category scrolls to its operations; tapping it again only clears the choice and the page stays put.
    func testClearingACategoryKeepsThePlace() {
        let app = launch([])
        openFinance(app)
        let home = app.buttons["operation-summary-home"]
        XCTAssertTrue(home.waitForExistence(timeout: 5))
        let start = home.frame.minY
        home.tap()
        XCTAssertTrue(home.isSelected)
        XCTAssertTrue(moved(home, above: start - 80), "Choosing scrolls down to the operations")

        // Back up to the categories once the scroll has stopped, then tap the same one to clear it.
        settle(home)
        for _ in 0..<6 where !home.isHittable { app.swipeDown(); settle(home) }
        XCTAssertTrue(home.isHittable)
        let before = home.frame.minY
        home.tap()
        sleep(1)
        XCTAssertFalse(home.isSelected)
        XCTAssertEqual(home.frame.minY, before, accuracy: 2, "Clearing the choice does not scroll")
        keep(app, "category-cleared")

        // Choosing another category scrolls again.
        let groceries = app.buttons["operation-summary-groceries"]
        let groceriesTop = groceries.frame.minY
        groceries.tap()
        XCTAssertTrue(groceries.isSelected)
        XCTAssertTrue(moved(groceries, above: groceriesTop - 80), "Choosing another category scrolls")
    }

    /// Waits until `element` stops moving: two readings a quarter second apart agree.
    private func settle(_ element: XCUIElement) {
        var last = element.frame.minY
        for _ in 0..<16 {
            usleep(250_000)
            let now = element.frame.minY
            if abs(now - last) < 0.5 { return }
            last = now
        }
    }

    /// Waits up to three seconds for the scroll animation to carry `element` above `limit`.
    private func moved(_ element: XCUIElement, above limit: CGFloat) -> Bool {
        for _ in 0..<12 {
            if !element.exists || element.frame.minY < limit { return true }
            usleep(250_000)
        }
        return false
    }

    /// Both designs in a few colours on the light and the dark theme, and at AX5.
    func testSnapshotsInColoursAndAtAX5() {
        let runs = [("confident", "original", "theme"), ("confident", "midnight", "peach"),
                    ("calmBank", "original", "theme"), ("calmBank", "midnight", "mint")]
        for (design, theme, colour) in runs {
            let app = launch(["-ryadom.design", design, "-ryadom.theme", theme, "-ryadom.financeCardTint.\(design)", colour,
                              "-ryadom-ui-income"])
            openFinance(app)
            XCTAssertTrue(app.buttons["expense-period-menu"].isHittable, design)
            XCTAssertTrue(app.buttons["quick-expense"].firstMatch.isHittable, design)
            keep(app, "finance-\(design)-\(theme)-\(colour)")
            app.terminate()
        }
        for design in ["confident", "calmBank"] {
            let app = launch(["-ryadom.design", design, "-ryadom.theme", "midnight",
                              "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"])
            openFinance(app)
            let menu = app.buttons["expense-period-menu"]
            XCTAssertTrue(menu.exists)
            XCTAssertTrue(app.buttons["expense-period-next"].exists)
            keep(app, "finance-\(design)-ax5")
            let expense = app.buttons["quick-expense"].firstMatch
            for _ in 0..<8 where !expense.isHittable { app.swipeUp() }
            XCTAssertTrue(expense.isHittable, design)
            keep(app, "finance-\(design)-ax5-button")
            app.terminate()
        }
    }

    private func launch(_ extra: [String]) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-ryadom-ui-testing", "-ryadom-ui-sample", "-AppleLanguages", "(ru)"] + extra
        app.launch()
        return app
    }

    private func openFinance(_ app: XCUIApplication) {
        let tab = app.tabBars.buttons.element(boundBy: 1)
        XCTAssertTrue(tab.waitForExistence(timeout: UIWait.launch))
        tab.tap()
        XCTAssertTrue(app.buttons["expense-period-menu"].waitForExistence(timeout: 5))
    }

    /// Where the page stops being readable: the top of the tab bar.
    private func bottomEdge(_ app: XCUIApplication) -> CGFloat {
        let bar = app.tabBars.firstMatch
        return bar.exists ? bar.frame.minY : app.windows.firstMatch.frame.maxY
    }

    private func keep(_ app: XCUIApplication, _ name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
