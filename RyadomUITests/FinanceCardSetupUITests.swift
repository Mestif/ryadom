import XCTest

/// «Настроить карточку»: lines and buttons switched off from the card's menu, the order from a saved setup,
/// «+ Доход» opening the income form, and snapshots in every design and at AX5.
final class FinanceCardSetupUITests: XCTestCase {
    private let designs = ["confident", "calmBank"]

    override func setUp() {
        continueAfterFailure = false
    }

    /// Changes the simulator's own setting through the UI and puts it back with «Вернуть как было» from «Внешний вид».
    func testHidingLinesAndTheIncomeButtonFromTheCardMenu() {
        let app = launch(income: true)
        let card = element(app, "finance-overview-card")
        XCTAssertTrue(card.waitForExistence(timeout: UIWait.launch))
        XCTAssertTrue(element(app, "finance-income").exists)
        XCTAssertTrue(element(app, "finance-cash-balance").exists)
        XCTAssertTrue(app.buttons["quick-income"].exists)
        XCTAssertTrue(app.buttons["quick-expense"].exists)

        // Long press on the big number, away from the card's buttons.
        element(app, "finance-budget-remainder").press(forDuration: 1.5)
        let customize = app.buttons["Настроить карточку"]
        keep(app, "card-menu")
        XCTAssertTrue(customize.waitForExistence(timeout: 5))
        customize.tap()
        XCTAssertTrue(app.buttons["close-finance-card-setup"].waitForExistence(timeout: 5))
        for id in ["finance-line-income", "finance-line-balance", "finance-button-income"] {
            switchOff(app, id)
        }
        keep(app, "setup-page")
        app.buttons["close-finance-card-setup"].tap()

        XCTAssertTrue(app.buttons["quick-expense"].waitForExistence(timeout: 5))
        XCTAssertFalse(element(app, "finance-income").exists, "«Доходы» is off")
        XCTAssertFalse(element(app, "finance-cash-balance").exists, "«Баланс» is off")
        XCTAssertFalse(app.buttons["quick-income"].exists, "«+ Доход» is off")
        XCTAssertTrue(app.buttons["edit-budget"].exists, "Other lines stay")
        keep(app, "today-trimmed")
        app.tabBars.buttons.element(boundBy: 1).tap()
        XCTAssertTrue(app.buttons["expense-period-next"].waitForExistence(timeout: 5))
        XCTAssertFalse(element(app, "finance-income").exists, "«Финансы» shares the setup")
        XCTAssertFalse(app.buttons["quick-income"].exists)

        // Back to the default through «Настройки → Внешний вид → Настроить карточку».
        app.buttons["open-settings"].tap()
        let appearance = app.buttons["open-appearance"]
        XCTAssertTrue(appearance.waitForExistence(timeout: 5))
        for _ in 0..<8 where !appearance.isHittable { app.swipeUp() }
        appearance.tap()
        let setupLink = app.buttons["open-finance-card-setup"]
        XCTAssertTrue(setupLink.waitForExistence(timeout: 5))
        for _ in 0..<6 where !setupLink.isHittable { app.swipeUp() }
        setupLink.tap()
        // The list makes its rows as they scroll in.
        let reset = app.buttons["finance-card-reset"]
        XCTAssertTrue(app.buttons["finance-headline-automatic"].waitForExistence(timeout: 5))
        for _ in 0..<8 where !(reset.exists && reset.isHittable) { app.swipeUp() }
        reset.tap()
        let incomeLine = app.switches["finance-line-income"]
        for _ in 0..<8 where !incomeLine.exists { app.swipeDown() }
        XCTAssertEqual(incomeLine.value as? String, "1")
        app.navigationBars.buttons.element(boundBy: 0).tap()
        app.navigationBars.buttons.element(boundBy: 0).tap()
        app.buttons["close-settings"].tap()
        XCTAssertTrue(app.buttons["quick-income"].waitForExistence(timeout: 5))
        XCTAssertTrue(element(app, "finance-income").exists)
    }

    func testIncomeButtonOpensTheIncomeForm() {
        let app = launch(income: true)
        let income = app.buttons["quick-income"]
        XCTAssertTrue(income.waitForExistence(timeout: 5))
        income.tap()
        let amount = app.textFields["entry-amount"]
        XCTAssertTrue(amount.waitForExistence(timeout: 5))
        amount.tap()
        amount.typeText("1500")
        let salary = app.buttons["category-income-salary"]
        for _ in 0..<6 where !(salary.exists && salary.isHittable) { app.swipeUp() }
        XCTAssertTrue(salary.isHittable, "The form opens as income")
        salary.tap()
        app.buttons["save-entry"].tap()
        let received = element(app, "finance-income")
        XCTAssertTrue(received.waitForExistence(timeout: 5))
        XCTAssertTrue(received.label.filter(\.isNumber).hasPrefix("1500"), received.label)
    }

    /// A saved setup is read at launch; the launch argument leaves the simulator's setting alone.
    func testSavedOrderAndHiddenBar() {
        let app = launch(income: false, setup: #"{"hidden":["progress"],"hidesExpenseButton":false,"hidesIncomeButton":false,"order":["budget","spent","progress","remaining","income","balance","overLimit"]}"#)
        let budget = app.buttons["edit-budget"]
        let spent = element(app, "finance-spent")
        XCTAssertTrue(budget.waitForExistence(timeout: 5))
        XCTAssertTrue(spent.exists)
        XCTAssertLessThan(budget.frame.minX, spent.frame.minX, "«Бюджет» was moved before «Потрачено»")
        XCTAssertFalse(app.progressIndicators.firstMatch.exists, "The bar is off")
        keep(app, "today-budget-first")
        app.terminate()

        let plain = launch(income: false)
        XCTAssertTrue(plain.buttons["edit-budget"].waitForExistence(timeout: 5))
        XCTAssertLessThan(element(plain, "finance-spent").frame.minX, plain.buttons["edit-budget"].frame.minX)
        XCTAssertTrue(plain.progressIndicators.firstMatch.exists)
    }

    func testSnapshotsInEveryDesignAndAtAX5() {
        for design in designs {
            let app = launch(income: true, extra: ["-ryadom.design", design])
            XCTAssertTrue(app.buttons["quick-income"].waitForExistence(timeout: 5), design)
            XCTAssertTrue(app.buttons["quick-expense"].isHittable && app.buttons["quick-income"].isHittable, design)
            assertSharedRow(app, design)
            keep(app, "today-\(design)")
            app.tabBars.buttons.element(boundBy: 1).tap()
            XCTAssertTrue(app.buttons["expense-period-next"].waitForExistence(timeout: 5))
            keep(app, "finance-\(design)")
            app.terminate()
        }
        // Without income «Расход» takes the whole row.
        let expenseOnly = launch(income: false)
        let alone = expenseOnly.buttons["quick-expense"]
        XCTAssertTrue(alone.waitForExistence(timeout: 5))
        XCTAssertFalse(expenseOnly.buttons["quick-income"].exists)
        XCTAssertGreaterThan(alone.frame.width, expenseOnly.windows.firstMatch.frame.width * 0.7)
        keep(expenseOnly, "today-expense-only")
        expenseOnly.terminate()

        let app = launch(income: true, extra: ["-ryadom.theme", "midnight",
                                               "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"])
        let income = app.buttons["quick-income"]
        XCTAssertTrue(app.buttons["quick-expense"].waitForExistence(timeout: 5))
        for _ in 0..<8 where !(income.exists && income.isHittable) { app.swipeUp() }
        XCTAssertTrue(income.isHittable)
        XCTAssertGreaterThanOrEqual(income.frame.minY, app.buttons["quick-expense"].frame.maxY, "One above the other at AX5")
        keep(app, "today-ax5")
    }

    /// «Расход» first, «Доход» beside it, equal widths across the card.
    private func assertSharedRow(_ app: XCUIApplication, _ context: String) {
        let expense = app.buttons["quick-expense"].frame
        let income = app.buttons["quick-income"].frame
        // The window, not the card: in «Спокойный» the card's frame reaches past the screen.
        let window = app.windows.firstMatch.frame
        XCTAssertEqual(expense.midY, income.midY, accuracy: 2, context)
        XCTAssertLessThan(expense.maxX, income.minX, context)
        XCTAssertEqual(expense.width, income.width, accuracy: 2, context)
        XCTAssertGreaterThan(expense.width + income.width, window.width * 0.7, context)
    }

    /// «Сегодня» repeats the chosen layout in a compact form; at AX5 the chart steps aside.
    func testTodayFollowsTheChosenLayout() {
        for (index, layout) in ["summary", "donut", "ranking", "daily"].enumerated() {
            let app = launch(income: false, extra: ["-ryadom.financeCardLayout", layout, "-ryadom.design", designs[index % designs.count]])
            XCTAssertTrue(app.buttons["quick-expense"].waitForExistence(timeout: UIWait.launch), layout)
            for other in ["donut", "ranking", "daily"] {
                XCTAssertEqual(element(app, "today-chart-\(other)").exists, other == layout, "\(layout): \(other)")
            }
            XCTAssertFalse(app.buttons["expense-period-next"].exists, "No period arrows on «Сегодня»")
            keep(app, "today-layout-\(layout)-\(designs[index % designs.count])")
            app.terminate()
        }
        let large = launch(income: false, extra: ["-ryadom.financeCardLayout", "donut",
                                                  "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"])
        XCTAssertTrue(large.buttons["quick-expense"].waitForExistence(timeout: UIWait.launch))
        XCTAssertFalse(element(large, "today-chart-donut").exists, "AX5 keeps the numbers only")
        XCTAssertTrue(element(large, "finance-spent-headline").exists)
        keep(large, "today-layout-donut-ax5")
    }

    private func launch(income: Bool, setup: String? = nil, extra: [String] = []) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-ryadom-ui-testing", "-ryadom-ui-sample", "-AppleLanguages", "(ru)"]
            + (income ? ["-ryadom-ui-income"] : [])
            // Quoted, so the argument domain reads it as text and not as a property list.
            + (setup.map { ["-ryadom.financeCardSetup", "\"" + $0.replacingOccurrences(of: "\"", with: "\\\"") + "\""] } ?? [])
            + extra
        app.launch()
        return app
    }

    private func element(_ app: XCUIApplication, _ id: String) -> XCUIElement {
        app.descendants(matching: .any)[id].firstMatch
    }

    private func switchOff(_ app: XCUIApplication, _ id: String) {
        let toggle = app.switches[id]
        for _ in 0..<6 where !(toggle.exists && toggle.isHittable) { app.swipeUp() }
        XCTAssertEqual(toggle.value as? String, "1", id)
        let control = toggle.switches.firstMatch
        (control.exists ? control : toggle).tap()
        XCTAssertEqual(toggle.value as? String, "0", id)
    }

    private func keep(_ app: XCUIApplication, _ name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
