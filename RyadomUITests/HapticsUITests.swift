import XCTest

/// «Вибрация при действиях»: key actions play their tap, scrolling and typing do not, and the switch in Settings
/// turns it off. Tests read what was played from the hidden «haptic-log» element: «kind count».
final class HapticsUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    func testKeyActionsPlayTheirTap() {
        let app = launch()
        XCTAssertEqual(log(app), "selection 0", "Nothing at launch")

        // A saved expense; typing the amount and picking a category on the way.
        app.buttons["quick-expense"].firstMatch.tap()
        let amount = app.textFields["entry-amount"]
        XCTAssertTrue(amount.waitForExistence(timeout: UIWait.launch))
        amount.typeText("12")
        let category = app.buttons["category-groceries"]
        let form = app.scrollViews["entry-form-scroll"]
        for _ in 0..<8 where !category.isHittable { form.swipeDown(velocity: .fast) }
        category.tap()
        app.buttons["add-entry"].tap()
        XCTAssertTrue(amount.waitForNonExistence(timeout: 5))
        XCTAssertEqual(log(app), "success 2", "Category chosen (1), then the expense saved (2); typing adds nothing")

        // The period on «Финансы».
        app.tabBars.buttons.element(boundBy: 1).tap()
        let menu = app.buttons["expense-period-menu"]
        XCTAssertTrue(menu.waitForExistence(timeout: 5))
        app.swipeUp()
        app.swipeDown()
        XCTAssertEqual(log(app), "success 2", "Scrolling and switching tabs add nothing")
        menu.tap()
        app.buttons["Неделя"].firstMatch.tap()
        XCTAssertEqual(log(app), "selection 3")

        // Ticking, unticking, deleting and «Отменить» in a list.
        app.tabBars.buttons.element(boundBy: 3).tap()
        let milk = app.buttons["shopping-Молоко"]
        XCTAssertTrue(milk.waitForExistence(timeout: 5))
        milk.tap()
        XCTAssertEqual(log(app), "selection 4")
        let checked = app.buttons["shopping-checked"]
        if checked.exists { checked.tap() }
        let ticked = app.buttons["shopping-Молоко"]
        XCTAssertTrue(ticked.waitForExistence(timeout: 5))
        ticked.tap()
        XCTAssertEqual(log(app), "selection 5", "Unticking too")

        let apples = app.buttons["shopping-Яблоки"]
        apples.swipeLeft()
        app.buttons["Удалить"].firstMatch.tap()
        let undo = app.buttons["undo-deletion"]
        XCTAssertTrue(undo.waitForExistence(timeout: 3))
        XCTAssertEqual(log(app), "impact 6")
        undo.tap()
        XCTAssertEqual(log(app), "selection 7")
    }

    func testReminderDoneIsASuccess() {
        let app = launch()
        app.tabBars.buttons.element(boundBy: 2).tap()
        let reminder = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "Приём у врача")).firstMatch
        XCTAssertTrue(reminder.waitForExistence(timeout: 5))
        reminder.scrolledIntoView(in: app)
        reminder.tap()
        // A row opens its card; the form is behind «Редактировать».
        let edit = app.buttons["event-card-edit"]
        XCTAssertTrue(edit.waitForExistence(timeout: 5))
        edit.tap()
        let done = app.buttons["Отметить выполненным"]
        for _ in 0..<6 where !done.isHittable { app.swipeUp() }
        done.tap()
        XCTAssertTrue(done.waitForNonExistence(timeout: 5))
        XCTAssertEqual(log(app), "success 1")
    }

    func testSwitchedOffPlaysNothing() {
        let app = launch(["-ryadom.haptics", "NO"])
        app.tabBars.buttons.element(boundBy: 3).tap()
        let milk = app.buttons["shopping-Молоко"]
        XCTAssertTrue(milk.waitForExistence(timeout: 5))
        milk.tap()
        let apples = app.buttons["shopping-Яблоки"]
        apples.swipeLeft()
        app.buttons["Удалить"].firstMatch.tap()
        XCTAssertTrue(app.buttons["undo-deletion"].waitForExistence(timeout: 3))
        XCTAssertEqual(log(app), "selection 0", "No tap with the switch off")
    }

    /// The switch sits in Settings, on by default, in ru/en/es and at AX5.
    func testSwitchInSettings() {
        for (language, title) in [("ru", "Вибрация при действиях"), ("en", "Haptics for actions"), ("es", "Vibración en acciones")] {
            var extra = ["-AppleLanguages", "(\(language))"]
            if language == "ru" { extra += ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"] }
            let app = launch(extra, language: false)
            let settings = app.buttons["open-settings"].firstMatch
            XCTAssertTrue(settings.waitForExistence(timeout: UIWait.launch))
            settings.tap()
            let toggle = app.switches["haptics-toggle"].firstMatch
            for _ in 0..<12 where !toggle.isHittable { app.swipeUp() }
            XCTAssertTrue(toggle.isHittable, language)
            XCTAssertTrue(toggle.label.hasPrefix(title), "\(language): \(toggle.label)")
            XCTAssertEqual(toggle.value as? String, "1", "On by default")
            let attachment = XCTAttachment(screenshot: app.screenshot())
            attachment.name = "haptics-settings-\(language)"
            attachment.lifetime = .keepAlways
            add(attachment)
            app.terminate()
        }
    }

    private func log(_ app: XCUIApplication) -> String {
        let element = app.descendants(matching: .any)["haptic-log"].firstMatch
        XCTAssertTrue(element.waitForExistence(timeout: 3))
        return element.label
    }

    private func launch(_ extra: [String] = [], language: Bool = true) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-ryadom-ui-testing", "-ryadom-ui-sample"] + (language ? ["-AppleLanguages", "(ru)"] : []) + extra
        app.launch()
        return app
    }
}
