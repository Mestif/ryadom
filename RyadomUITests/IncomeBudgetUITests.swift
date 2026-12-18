import XCTest

final class IncomeBudgetUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    func testEnableIncomeAndRecordSalary() {
        let app = XCUIApplication()
        app.launchArguments = ["-ryadom-ui-testing", "-ryadom-ui-sample", "-AppleLanguages", "(ru)"]
        app.launch()

        app.tabBars.buttons.element(boundBy: 1).tap()
        XCTAssertFalse(app.descendants(matching: .any)["finance-income-section"].exists)
        XCTAssertFalse(app.segmentedControls["history-kind"].exists)
        app.buttons["open-settings"].tap()
        let toggle = app.switches["include-income"]
        reveal(toggle, in: app)
        XCTAssertEqual(toggle.value as? String, "0")
        toggle.tap()
        XCTAssertEqual(toggle.value as? String, "1")
        app.buttons["close-settings"].tap()

        let add = app.buttons["add-finance-income"]
        reveal(add, in: app)
        add.tap()
        let amount = app.textFields["entry-amount"]
        XCTAssertTrue(amount.waitForExistence(timeout: 5))
        XCTAssertFalse(app.descendants(matching: .any)["entry-kind"].exists)
        XCTAssertFalse(app.buttons["category-groceries"].exists)
        amount.tap()
        amount.typeText("1500")
        let salary = app.buttons["category-income-salary"]
        reveal(salary, in: app)
        salary.tap()
        app.buttons["save-entry"].tap()

        let periodTotal = app.descendants(matching: .any)["income-period-total"].firstMatch
        reveal(periodTotal, in: app)
        XCTAssertEqual(periodTotal.label.filter(\.isNumber), "150000")
        app.tabBars.buttons.element(boundBy: 0).tap()
        let incomeTotal = app.descendants(matching: .any)["finance-income"].firstMatch
        XCTAssertTrue(incomeTotal.waitForExistence(timeout: 5))
        XCTAssertTrue(incomeTotal.label.contains("Доходы"))
        XCTAssertTrue(incomeTotal.label.filter(\.isNumber).hasPrefix("1500"))
        let balance = app.descendants(matching: .any)["finance-cash-balance"].firstMatch
        XCTAssertTrue(balance.exists)
        let remainder = app.descendants(matching: .any)["finance-budget-remainder"].firstMatch
        let headline = app.descendants(matching: .any)["finance-balance-headline"].firstMatch
        assertAmount(remainder, title: "Осталось", digits: "32270")
        XCTAssertFalse(headline.exists)
        app.tabBars.buttons.element(boundBy: 1).tap()
        XCTAssertTrue(balance.waitForExistence(timeout: 5))
        assertAmount(remainder, title: "Осталось", digits: "32270")

        app.tabBars.buttons.element(boundBy: 0).tap()
        app.buttons["edit-budget"].tap()
        let remove = app.buttons["Убрать бюджет"]
        XCTAssertTrue(remove.waitForExistence(timeout: 5))
        remove.tap()
        app.sheets.buttons["Убрать бюджет"].tap()

        assertAmount(headline, title: "Баланс", digits: "122270")
        XCTAssertFalse(remainder.exists)
        app.tabBars.buttons.element(boundBy: 1).tap()
        assertAmount(headline, title: "Баланс", digits: "122270")
        let search = app.textFields["operation-search"]
        reveal(search, in: app)
        search.tap()
        search.typeText("1500\n")
        let saved = app.buttons.matching(identifier: "history-operation")
            .matching(NSPredicate(format: "label CONTAINS %@ AND label CONTAINS %@", "Зарплата", "+")).firstMatch
        XCTAssertTrue(saved.waitForExistence(timeout: 5))
    }

    func testImportedIncomeCanBeEditedDeletedAndRestoredAndHistoryFiltersByType() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-ryadom-ui-testing", "-ryadom-ui-income-section", "-AppleLanguages", "(ru)", "-AppleLocale", "ru_BY"]
        app.launch()
        app.tabBars.buttons.element(boundBy: 1).tap()

        let total = app.descendants(matching: .any)["income-period-total"].firstMatch
        reveal(total, in: app)
        XCTAssertEqual(total.label.filter(\.isNumber), "67500")
        let income = operation("Доход из выписки", identifier: "income-period-operation", in: app)
        reveal(income, in: app)
        income.tap()
        // The row opens the short card first; «Редактировать» opens the form.
        let edit = app.buttons["operation-card-edit"]
        XCTAssertTrue(edit.waitForExistence(timeout: 5))
        edit.tap()
        let refund = app.buttons["category-income-refund"]
        reveal(refund, in: app)
        refund.tap()
        XCTAssertTrue(app.descendants(matching: .any)["imported-entry-details"].firstMatch.exists)
        app.buttons["save-entry"].tap()

        let refunds = app.buttons["income-summary-income-refund"]
        reveal(refunds, in: app)
        XCTAssertEqual(refunds.label.filter(\.isNumber), "52500")
        reveal(income, in: app)
        income.tap()
        XCTAssertTrue(edit.waitForExistence(timeout: 5))
        edit.tap()
        let delete = app.buttons["delete-entry"]
        reveal(delete, in: app)
        delete.tap()
        let confirmations = app.buttons.matching(identifier: "confirm-delete-entry")
        XCTAssertTrue(confirmations.firstMatch.waitForExistence(timeout: 5))
        let confirm = try XCTUnwrap(confirmations.allElementsBoundByIndex.first(where: \.isHittable))
        confirm.tap()
        let undo = app.buttons["undo-deletion"]
        XCTAssertTrue(undo.waitForExistence(timeout: 4))
        undo.tap()
        reveal(total, in: app)
        XCTAssertEqual(total.label.filter(\.isNumber), "67500")

        let allIncome = app.buttons["all-period-income"]
        reveal(allIncome, in: app)
        allIncome.tap()
        let picker = app.segmentedControls
        let incomeFilter = picker.buttons["Доходы"]
        XCTAssertTrue(incomeFilter.waitForExistence(timeout: 5))
        XCTAssertTrue(incomeFilter.isSelected)
        let expense = operation("Тестовый расход", in: app)
        let historyIncome = operation("Доход из выписки", in: app)
        XCTAssertTrue(historyIncome.exists)
        XCTAssertFalse(expense.exists)
        XCTAssertFalse(operation("Поступление в прошлом месяце", in: app).exists)

        picker.buttons["Расходы"].tap()
        XCTAssertTrue(expense.waitForExistence(timeout: 5))
        XCTAssertFalse(historyIncome.exists)
        picker.buttons["Все"].tap()
        XCTAssertTrue(expense.exists)
        XCTAssertTrue(historyIncome.waitForExistence(timeout: 5))
    }

    func testIncomeSectionUsesTheSelectedPeriod() {
        let app = XCUIApplication()
        app.launchArguments = ["-ryadom-ui-testing", "-ryadom-ui-income-section", "-AppleLanguages", "(ru)", "-AppleLocale", "ru_BY"]
        app.launch()
        app.tabBars.buttons.element(boundBy: 1).tap()
        let period = app.staticTexts["expense-period-date"]
        XCTAssertTrue(period.waitForExistence(timeout: 5))
        let initialPeriod = period.label
        let previous = app.buttons["expense-period-previous"]
        XCTAssertTrue(previous.isHittable)
        previous.tap()
        let changed = XCTNSPredicateExpectation(predicate: NSPredicate(format: "label != %@", initialPeriod), object: period)
        XCTAssertEqual(XCTWaiter.wait(for: [changed], timeout: 5), .completed)

        let total = app.descendants(matching: .any)["income-period-total"].firstMatch
        reveal(total, in: app)
        XCTAssertEqual(total.label.filter(\.isNumber), "30000")
    }

    private func operation(_ note: String, identifier: String = "history-operation", in app: XCUIApplication) -> XCUIElement {
        app.buttons.matching(identifier: identifier).matching(NSPredicate(format: "label CONTAINS %@", note)).firstMatch
    }

    private func assertAmount(_ element: XCUIElement, title: String, digits: String,
                              file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertTrue(element.waitForExistence(timeout: 5), file: file, line: line)
        XCTAssertTrue(element.label.contains(title), file: file, line: line)
        XCTAssertEqual(element.label.filter(\.isNumber), digits, file: file, line: line)
    }

    private func reveal(_ element: XCUIElement, in app: XCUIApplication) {
        let window = app.windows.firstMatch
        let top = window.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.30))
        let bottom = window.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.72))
        for _ in 0..<16 where !element.isHittable {
            if element.exists && element.frame.midY < window.frame.midY {
                top.press(forDuration: 0.05, thenDragTo: bottom, withVelocity: .slow, thenHoldForDuration: 0.2)
            } else {
                bottom.press(forDuration: 0.05, thenDragTo: top, withVelocity: .slow, thenHoldForDuration: 0.2)
            }
        }
        XCTAssertTrue(element.isHittable)
    }
}
