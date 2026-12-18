import XCTest

/// A fresh family (starter categories, no operations, lists or reminders): every screen shows one empty state
/// with its first action, and that action opens the right form. Both designs, light and dark, AX5, ru/en/es.
final class EmptyStatesUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    func testFirstActionsOpenTheirForms() {
        let runs: [(String, [String])] = [
            ("confident-light", ["-ryadom.design", "confident", "-ryadom.theme", "original"]),
            ("calm-dark", ["-ryadom.design", "calmBank", "-ryadom.theme", "midnight"]),
        ]
        for (name, extra) in runs {
            let app = launch(extra)

            // «Сегодня»: no expenses yet, no «Все», «Добавить расход» opens the expense form.
            let addExpense = app.buttons["empty-add-expense"]
            reach(addExpense, in: app)
            XCTAssertFalse(app.buttons["today-all-operations"].exists, name)
            keep(app, "today-\(name)")
            addExpense.tap()
            XCTAssertTrue(app.textFields["entry-amount"].waitForExistence(timeout: 5), "\(name): the expense form")
            cancel(app)

            // «Финансы»: the empty history offers the first expense; no upcoming charges without recurring payments.
            app.tabBars.buttons.element(boundBy: 1).tap()
            let historyAdd = app.buttons["empty-history-add-expense"]
            reach(historyAdd, in: app)
            XCTAssertFalse(app.descendants(matching: .any)["upcoming-charges"].exists, name)
            keep(app, "finance-\(name)")
            historyAdd.tap()
            XCTAssertTrue(app.textFields["entry-amount"].waitForExistence(timeout: 5), "\(name): the expense form from history")
            cancel(app)

            // «Отчёты»: a phrase instead of an empty chart.
            let reports = app.buttons["open-reports"]
            reach(reports, in: app)
            reports.tap()
            XCTAssertTrue(app.descendants(matching: .any)["empty-report-year"].firstMatch.waitForExistence(timeout: 5), name)
            XCTAssertFalse(app.descendants(matching: .any)["report-year-spent"].exists)
            keep(app, "reports-\(name)")
            app.buttons["close-reports"].tap()

            // «Напоминания»: «Новое напоминание» opens the reminder form.
            app.tabBars.buttons.element(boundBy: 2).tap()
            let newEvent = app.buttons["empty-new-event"]
            reach(newEvent, in: app)
            keep(app, "reminders-\(name)")
            newEvent.tap()
            XCTAssertTrue(app.textFields["event-title"].waitForExistence(timeout: 5), "\(name): the reminder form")
            cancel(app)

            // «Списки»: «Новый список» opens the list editor; a new empty list asks for the first item.
            app.tabBars.buttons.element(boundBy: 3).tap()
            let newList = app.buttons["new-list"].firstMatch
            XCTAssertTrue(newList.waitForExistence(timeout: 5))
            XCTAssertTrue(app.descendants(matching: .any)["empty-lists"].firstMatch.exists, name)
            keep(app, "lists-\(name)")
            newList.tap()
            let listName = app.textFields["list-name"]
            XCTAssertTrue(listName.waitForExistence(timeout: 5), "\(name): the list editor")
            listName.tap()
            listName.typeText("Продукты")
            app.buttons["save-list"].tap()
            XCTAssertTrue(app.staticTexts["Добавьте первую покупку"].waitForExistence(timeout: 5), name)
            keep(app, "empty-list-\(name)")
            app.terminate()
        }
    }

    /// A filter that leaves nothing: «Сбросить фильтр» brings every operation back.
    func testFilterThatFindsNothingCanBeReset() {
        let app = XCUIApplication()
        app.launchArguments = ["-ryadom-ui-testing", "-ryadom-ui-sample", "-AppleLanguages", "(ru)"]
        app.launch()
        app.tabBars.buttons.element(boundBy: 1).tap()
        // The previous period has no operations in the sample: step back a year with the arrows.
        let previous = app.buttons["expense-period-previous"]
        XCTAssertTrue(previous.waitForExistence(timeout: 5))
        for _ in 0..<13 { previous.tap() }
        let reset = app.buttons["reset-operation-filters"]
        reach(reset, in: app)
        keep(app, "filtered-empty")
        reset.tap()
        XCTAssertTrue(app.buttons.matching(identifier: "history-operation").firstMatch.waitForExistence(timeout: 5),
                      "Every date shows again")
        XCTAssertFalse(reset.exists)
    }

    func testLargestTextAndLanguages() {
        let large = launch(["-ryadom.theme", "midnight", "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"])
        let addExpense = large.buttons["empty-add-expense"]
        reach(addExpense, in: large)
        XCTAssertLessThanOrEqual(addExpense.frame.maxX, large.windows.firstMatch.frame.maxX + 1)
        keep(large, "today-ax5")
        large.tabBars.buttons.element(boundBy: 3).tap()
        XCTAssertTrue(large.buttons["new-list"].firstMatch.waitForExistence(timeout: 5))
        keep(large, "lists-ax5")
        large.terminate()

        for (language, expense, list) in [("en", "Add expense", "New list"), ("es", "Añadir gasto", "Nueva lista")] {
            let app = launch([], language: language)
            let addExpense = app.buttons["empty-add-expense"]
            reach(addExpense, in: app)
            XCTAssertEqual(addExpense.label, expense, language)
            app.tabBars.buttons.element(boundBy: 3).tap()
            let newList = app.buttons["new-list"].firstMatch
            XCTAssertTrue(newList.waitForExistence(timeout: 5))
            XCTAssertEqual(newList.label, list, language)
            keep(app, "lists-\(language)")
            app.terminate()
        }
    }

    private func launch(_ extra: [String], language: String = "ru") -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-ryadom-ui-testing", "-ryadom-ui-starter-categories", "-AppleLanguages", "(\(language))"] + extra
        app.launch()
        return app
    }

    private func reach(_ element: XCUIElement, in app: XCUIApplication) {
        XCTAssertTrue(element.waitForExistence(timeout: UIWait.launch), element.identifier)
        for _ in 0..<8 where !element.isHittable { app.swipeUp() }
        XCTAssertTrue(element.isHittable, element.identifier)
    }

    private func cancel(_ app: XCUIApplication) {
        let cancel = app.buttons.matching(NSPredicate(format: "label IN %@", ["Отмена", "Cancel", "Cancelar"])).firstMatch
        XCTAssertTrue(cancel.waitForExistence(timeout: 5))
        cancel.tap()
    }

    private func keep(_ app: XCUIApplication, _ name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
