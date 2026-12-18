import XCTest

/// «Бюджет по категориям»: off by default; limits from the Finance page and from a category row,
/// «осталось … из …» and «сверх лимита» in the rows, the count on the card and the hint about the monthly budget.
/// The sample month: groceries 72,50, home 96,00, health 54,00, family 36,00, transport 18,80; budget 600,00.
final class CategoryBudgetUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    private func launch(_ extra: [String] = []) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-ryadom-ui-testing", "-ryadom-ui-sample", "-AppleLanguages", "(ru)"] + extra
        app.launch()
        return app
    }

    private var enabled: [String] { ["-ryadom.categoryBudgets", "YES"] }

    func testOffByDefaultAndSwitchedInSettings() {
        let app = launch()
        app.tabBars.buttons.element(boundBy: 1).tap()
        XCTAssertTrue(app.staticTexts["expense-period-date"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["operation-summary-home"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["category-limits"].exists)
        XCTAssertFalse(app.descendants(matching: .any)["categories-over-limit"].exists)

        app.tabBars.buttons.element(boundBy: 0).tap()
        app.buttons["open-settings"].tap()
        let toggle = app.switches["category-budgets-toggle"]
        reach(toggle, in: app)
        XCTAssertEqual(toggle.value as? String, "0")
        XCTAssertFalse(app.buttons["open-category-limits"].exists)
        toggle.tap()
        XCTAssertEqual(toggle.value as? String, "1")
        XCTAssertTrue(app.buttons["open-category-limits"].waitForExistence(timeout: 3))
        // The switch is kept on this phone: put it back for the other tests.
        toggle.tap()
        XCTAssertEqual(toggle.value as? String, "0")
        XCTAssertFalse(app.buttons["open-category-limits"].exists)
    }

    func testLimitsInRowsOnTheCardAndAgainstTheBudget() {
        let app = launch(enabled)
        app.tabBars.buttons.element(boundBy: 1).tap()
        let limits = app.buttons["category-limits"]
        XCTAssertTrue(limits.waitForExistence(timeout: 5))
        reach(limits, in: app)
        limits.tap()

        type("50", into: "groceries", in: app)
        type("200", into: "home", in: app)
        XCTAssertFalse(app.staticTexts["category-limits-over-budget"].exists, "250 is within the budget of 600")
        type("500", into: "transport", in: app)
        XCTAssertTrue(app.staticTexts["category-limits-over-budget"].waitForExistence(timeout: 3))
        XCTAssertTrue(app.staticTexts["category-limits-over-budget"].label.contains("150,00"))
        keep(app, "1-limits-page")
        app.buttons["close-category-limits"].tap()

        let over = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", "Сверх лимита на 22,50")).firstMatch
        XCTAssertTrue(over.waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", "Осталось 104,00")).firstMatch.exists)
        XCTAssertTrue(app.staticTexts["category-limits-over-budget"].exists)
        let count = app.descendants(matching: .any)["categories-over-limit"].firstMatch
        XCTAssertTrue(count.exists)
        XCTAssertTrue(count.label.contains("1"))
        keep(app, "2-finance-rows")
        app.swipeDown(); app.swipeDown()
        keep(app, "3-finance-card")

        app.tabBars.buttons.element(boundBy: 0).tap()
        XCTAssertTrue(app.descendants(matching: .any)["categories-over-limit"].firstMatch.waitForExistence(timeout: 5))
        keep(app, "4-today-card")

        // A week has no monthly limits: the rows are as before.
        app.tabBars.buttons.element(boundBy: 1).tap()
        let menu = app.buttons["expense-period-menu"]
        XCTAssertTrue(menu.waitForExistence(timeout: 5))
        reach(menu, in: app, up: false)
        menu.tap()
        let week = app.buttons["Неделя"]
        if week.waitForExistence(timeout: 3) {
            week.tap()
            XCTAssertTrue(app.staticTexts["expense-period-date"].waitForExistence(timeout: 3))
            XCTAssertFalse(app.buttons["category-limits"].exists)
            XCTAssertFalse(app.descendants(matching: .any)["categories-over-limit"].exists)
        }
    }

    func testLimitFromACategoryRow() {
        let app = launch(enabled)
        app.tabBars.buttons.element(boundBy: 1).tap()
        let row = app.buttons["operation-summary-groceries"]
        XCTAssertTrue(row.waitForExistence(timeout: 5))
        reach(row, in: app)
        row.press(forDuration: 1.2)
        let item = app.buttons["Лимит на месяц"]
        XCTAssertTrue(item.waitForExistence(timeout: 3))
        item.tap()

        let field = app.textFields["category-limit-groceries"]
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        let focused = NSPredicate(format: "hasKeyboardFocus == true")
        XCTAssertEqual(XCTWaiter().wait(for: [expectation(for: focused, evaluatedWith: field)], timeout: 3), .completed,
                       "The field of the pressed category takes the keyboard")
        app.typeText("100")
        app.buttons["close-category-limits"].tap()
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", "Осталось 27,50")).firstMatch
            .waitForExistence(timeout: 5))
        XCTAssertFalse(app.descendants(matching: .any)["categories-over-limit"].exists)
    }

    func testLargestTextInTheDarkTheme() {
        let app = launch(enabled + ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL",
                                    "-ryadom.theme", "midnight"])
        app.tabBars.buttons.element(boundBy: 1).tap()
        let limits = app.buttons["category-limits"]
        XCTAssertTrue(limits.waitForExistence(timeout: 5))
        reach(limits, in: app)
        limits.tap()
        type("50", into: "groceries", in: app)
        type("500", into: "home", in: app)
        app.swipeDown()
        keep(app, "5-large-limits-1")
        for index in 2...4 {
            app.swipeUp()
            keep(app, "5-large-limits-\(index)")
        }
        app.buttons["close-category-limits"].tap()
        let over = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", "Сверх лимита")).firstMatch
        reach(over, in: app)
        XCTAssertTrue(over.isHittable)
        keep(app, "6-large-rows")
        let count = app.descendants(matching: .any)["categories-over-limit"].firstMatch
        reach(count, in: app, up: false)
        keep(app, "7-large-card")
    }

    // MARK: Helpers

    private func type(_ text: String, into categoryID: String, in app: XCUIApplication) {
        let field = app.textFields["category-limit-\(categoryID)"]
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        reach(field, in: app)
        field.tap()
        field.typeText(text)
    }

    /// Scrolls towards the element until it can be tapped. Short drags without momentum: with the keyboard up at AX5
    /// the visible part of a form is smaller than one swipe, and swipes would jump over the field back and forth.
    private func reach(_ element: XCUIElement, in app: XCUIApplication, up: Bool = true) {
        var drags = 0
        while !element.isHittable && drags < 16 {
            let window = app.windows.firstMatch
            let below = element.exists ? element.frame.midY > window.frame.midY : up
            let top = window.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.25))
            let middle = window.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
            if below {
                middle.press(forDuration: 0.05, thenDragTo: top, withVelocity: .slow, thenHoldForDuration: 0.3)
            } else {
                top.press(forDuration: 0.05, thenDragTo: middle, withVelocity: .slow, thenHoldForDuration: 0.3)
            }
            drags += 1
        }
        if !element.isHittable { keep(app, "unreachable") }
        XCTAssertTrue(element.isHittable, "\(element) is reachable")
    }

    private func keep(_ app: XCUIApplication, _ name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
