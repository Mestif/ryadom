import XCTest

/// The largest accessibility text size (AX5) on «Напоминания», «Списки», Settings and their pages, the expense form
/// and the icon picker: every control is still reachable by scrolling. Screenshots are kept for review.
/// «Сегодня» and «Финансы» are checked separately.
final class LargeTextUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    private func launch(_ extra: [String] = []) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-ryadom-ui-testing", "-ryadom-ui-sample",
                               "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"] + extra
        app.launch()
        return app
    }

    func testRemindersAndEventEditor() {
        let app = launch()
        app.tabBars.buttons.element(boundBy: 2).tap()
        let newEvent = app.buttons["new-event"].firstMatch
        XCTAssertTrue(newEvent.waitForExistence(timeout: 5))
        keep(app, "reminders-1")
        app.swipeUp()
        keep(app, "reminders-2")
        app.swipeUp()
        keep(app, "reminders-3")
        app.swipeDown()
        app.swipeDown()

        reach(newEvent, in: app, up: false)
        newEvent.tap()
        XCTAssertTrue(app.textFields["event-title"].waitForExistence(timeout: 5))
        keep(app, "event-1")
        app.textFields["event-title"].tap()
        app.textFields["event-title"].typeText("Врач")
        app.swipeUp()
        keep(app, "event-2")
        app.swipeUp()
        keep(app, "event-3")
        XCTAssertTrue(app.buttons["save-event"].exists)
    }

    func testListsAndIconPicker() {
        let app = launch()
        app.tabBars.buttons.element(boundBy: 3).tap()
        XCTAssertTrue(app.buttons["select-shopping-list"].firstMatch.waitForExistence(timeout: 5))
        keep(app, "lists-1")
        app.swipeUp()
        keep(app, "lists-2")
        app.swipeUp()
        keep(app, "lists-3")
        let notes = app.buttons["new-note"]
        reach(notes, in: app)
        XCTAssertTrue(notes.isHittable)
        app.swipeDown()
        app.swipeDown()
        app.swipeDown()

        let newList = app.buttons["new-list"].firstMatch
        reach(newList, in: app, up: false)
        newList.tap()
        XCTAssertTrue(app.buttons["list-icon-storefront"].waitForExistence(timeout: 5))
        keep(app, "icons-1")
        app.swipeUp()
        keep(app, "icons-2")
    }

    func testSettings() {
        let app = launch()
        app.buttons["open-settings"].tap()
        XCTAssertTrue(app.buttons["close-settings"].waitForExistence(timeout: 5))
        for index in 1...9 {
            keep(app, "settings-\(index)")
            app.swipeUp()
        }
        keep(app, "settings-10")
        XCTAssertTrue(app.switches["hide-amounts-toggle"].exists)
    }

    func testSettingsPages() {
        let app = launch(["-ryadom-ui-statement"])
        app.buttons["open-settings"].tap()
        for (row, name, swipes) in [("open-appearance", "appearance", 6), ("open-categories", "categories", 2),
                                    ("open-statement-import", "import", 4), ("open-operation-export", "export", 2),
                                    ("open-apple-pay-setup", "apple-pay", 4), ("open-currencies", "currencies", 1)] {
            let button = app.buttons[row]
            XCTAssertTrue(button.waitForExistence(timeout: 5), row)
            reach(button, in: app)
            button.tap()
            sleep(1)
            keep(app, "\(name)-0")
            for index in 1...swipes {
                app.swipeUp()
                keep(app, "\(name)-\(index)")
            }
            if name == "categories" {
                let add = app.buttons["categories-new"]
                XCTAssertTrue(add.waitForExistence(timeout: 5))
                add.tap()
                XCTAssertTrue(app.textFields["category-name"].waitForExistence(timeout: 5))
                keep(app, "category-editor-0")
                app.swipeUp()
                keep(app, "category-editor-1")
                app.swipeUp()
                keep(app, "category-editor-2")
                app.buttons.matching(NSPredicate(format: "label IN %@", ["Отмена", "Отменить"])).firstMatch.tap()
                sleep(1)
            }
            goBack(app)
        }
    }

    func testExpenseForm() {
        let app = launch()
        let expense = app.buttons["quick-expense"].firstMatch
        XCTAssertTrue(expense.waitForExistence(timeout: 5))
        reach(expense, in: app)
        expense.tap()
        XCTAssertTrue(app.textFields["entry-amount"].waitForExistence(timeout: 5))
        keep(app, "expense-1")
        app.swipeUp()
        keep(app, "expense-2")
        app.swipeUp()
        keep(app, "expense-3")
    }

    func testToday() {
        let app = launch()
        XCTAssertTrue(app.buttons["today-money"].waitForExistence(timeout: 5))
        for index in 1...5 {
            keep(app, "today-\(index)")
            app.swipeUp()
        }
        keep(app, "today-6")
        app.swipeDown(); app.swipeDown(); app.swipeDown(); app.swipeDown(); app.swipeDown()

        let budget = app.buttons["edit-budget"]
        reach(budget, in: app)
        budget.tap()
        XCTAssertTrue(app.textFields["budget-amount"].waitForExistence(timeout: 5))
        keep(app, "budget-1")
        app.swipeUp()
        keep(app, "budget-2")
        XCTAssertTrue(app.buttons["save-budget"].exists)
        app.buttons.matching(NSPredicate(format: "label IN %@", ["Отмена", "Отменить"])).firstMatch.tap()

        let inbox = app.buttons["open-inbox"]
        reach(inbox, in: app)
        inbox.tap()
        sleep(1)
        keep(app, "inbox-1")
        app.swipeUp()
        keep(app, "inbox-2")
    }

    /// Every layout of the finance card, then the categories and the history below it.
    func testFinance() {
        for layout in ["summary", "donut", "ranking", "daily"] {
            let app = launch(["-ryadom.financeCardLayout", layout])
            app.tabBars.buttons.element(boundBy: 1).tap()
            XCTAssertTrue(app.staticTexts["expense-period-date"].waitForExistence(timeout: 5))
            keep(app, "finance-\(layout)-1")
            app.swipeUp()
            keep(app, "finance-\(layout)-2")
            if layout == "summary" {
                for index in 3...6 {
                    app.swipeUp()
                    keep(app, "finance-\(layout)-\(index)")
                }
                let filters = app.buttons["operation-filters"]
                reach(filters, in: app, up: false)
                XCTAssertTrue(filters.isHittable)
            }
            app.terminate()
        }
    }

    // MARK: Helpers

    /// Scrolls towards the element until it can be tapped.
    private func reach(_ element: XCUIElement, in app: XCUIApplication, up: Bool = true) {
        var swipes = 0
        while !element.isHittable && swipes < 12 {
            let window = app.windows.firstMatch.frame
            let below = element.exists ? element.frame.midY > window.midY : up
            if below { app.swipeUp() } else { app.swipeDown() }
            swipes += 1
        }
        // A tap while the list is still moving only stops it.
        if swipes > 0 { sleep(1) }
        XCTAssertTrue(element.isHittable, "\(element) is reachable")
    }

    /// The back button of a pushed page; never «Готово», which closes Settings.
    private func goBack(_ app: XCUIApplication) {
        let back = app.navigationBars.buttons.element(boundBy: 0)
        XCTAssertTrue(back.waitForExistence(timeout: 5))
        XCTAssertNotEqual(back.identifier, "close-settings")
        back.tap()
        XCTAssertTrue(app.buttons["close-settings"].waitForExistence(timeout: 5))
    }

    private func keep(_ app: XCUIApplication, _ name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
