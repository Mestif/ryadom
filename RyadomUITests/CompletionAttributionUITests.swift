import XCTest

final class CompletionAttributionUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    func testShoppingAttributionIsRecordedWhileHidden() {
        let app = launch()
        app.tabBars.buttons.element(boundBy: 3).tap()
        let milk = app.buttons["shopping-Молоко"]
        XCTAssertTrue(milk.waitForExistence(timeout: 5))
        milk.tap()
        app.buttons["shopping-checked"].tap()
        XCTAssertTrue(milk.waitForExistence(timeout: 5))
        XCTAssertTrue(showsAttribution(on: milk))
        let markedHeight = milk.frame.height

        setVisibility(false, in: app)
        XCTAssertFalse(showsAttribution(on: milk))
        XCTAssertEqual(milk.frame.height, markedHeight, accuracy: 1)
        let apples = app.buttons["shopping-Яблоки"]
        apples.tap()
        XCTAssertFalse(showsAttribution(on: apples))

        setVisibility(true, in: app)
        XCTAssertTrue(showsAttribution(on: apples))
        keep(app, "shopping-completion")
        apples.tap()
        XCTAssertFalse(showsAttribution(on: apples))
    }

    func testShoppingAttributionAtLargestTextSize() {
        let app = launch(["-ryadom.design", "calmBank", "-ryadom.theme", "midnight",
                          "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"])
        app.tabBars.buttons.element(boundBy: 3).tap()
        let milk = app.buttons["shopping-Молоко"]
        reveal(milk, in: app)
        milk.tap()
        let checked = app.buttons["shopping-checked"]
        reveal(checked, in: app)
        checked.tap()
        reveal(milk, in: app)
        XCTAssertTrue(showsAttribution(on: milk))
        if milk.frame.maxY > app.tabBars.firstMatch.frame.minY { app.swipeUp(velocity: .slow) }
        keep(app, "shopping-completion-ax5")
    }

    func testCompletedReminderShowsWhoAndWhenInTheCalendar() {
        let app = launch(["-ryadom-ui-overdue-event", "-ryadom.reminderTracking", "YES"])
        let overdue = app.buttons["home-event-overdue"]
        reveal(overdue, in: app)
        overdue.tap()
        let done = app.buttons["event-card-done"]
        reveal(done, in: app)
        done.tap()
        XCTAssertTrue(done.waitForNonExistence(timeout: 5))

        app.tabBars.buttons.element(boundBy: 2).tap()
        var calendar = Calendar.current
        calendar.firstWeekday = 2
        let yesterday = calendar.date(byAdding: .day, value: -1, to: .now)!
        if !calendar.isDate(yesterday, equalTo: .now, toGranularity: .weekOfYear) {
            app.buttons["Предыдущая неделя"].tap()
        }
        let label = yesterday.formatted(.dateTime.weekday(.wide).day().month(.wide).locale(Locale(identifier: "ru_BY")))
        let day = app.buttons.matching(NSPredicate(format: "label == %@", label)).firstMatch
        reveal(day, in: app)
        day.tap()
        // With «Отмечать выполнение» the done ones of the day are folded into «Выполнено · 1».
        let fold = app.buttons["done-events-heading"]
        reveal(fold, in: app)
        fold.tap()
        let row = app.buttons.matching(identifier: "done-event")
            .matching(NSPredicate(format: "label CONTAINS %@", "Оплатить кружок")).firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 5))
        XCTAssertTrue(row.label.contains("Выполнено · Аня, "), row.label)
        keep(app, "reminder-completion-calendar")
        setVisibility(false, in: app)
        XCTAssertTrue(row.label.contains("Выполнено"), row.label)
        XCTAssertFalse(row.label.contains("Выполнено · Аня, "), row.label)
    }

    private func launch(_ extra: [String] = []) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-ryadom-ui-testing", "-ryadom-ui-sample", "-ryadom-ui-completion",
                               "-AppleLanguages", "(ru)", "-AppleLocale", "ru_BY"] + extra
        app.launch()
        return app
    }

    private func showsAttribution(on row: XCUIElement) -> Bool {
        row.label.contains("Аня · ") || row.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", "Аня · ")).firstMatch.exists
    }

    private func setVisibility(_ visible: Bool, in app: XCUIApplication) {
        app.buttons["open-settings"].firstMatch.tap()
        let setting = app.switches["show-completion-attribution"]
        reveal(setting, in: app)
        XCTAssertEqual(setting.value as? String, visible ? "0" : "1")
        setting.tap()
        let updated = XCTNSPredicateExpectation(predicate: NSPredicate(format: "value == %@", visible ? "1" : "0"), object: setting)
        XCTAssertEqual(XCTWaiter.wait(for: [updated], timeout: 5), .completed)
        app.buttons["close-settings"].tap()
    }

    private func reveal(_ element: XCUIElement, in app: XCUIApplication) {
        let window = app.windows.firstMatch
        let top = window.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.3))
        let middle = window.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.6))
        // Hittable is not enough: a switch half under the tab bar or the screen's bottom edge takes no tap.
        let shown = { element.isHittable && element.frame.minY > window.frame.minY + 100
            && element.frame.maxY < window.frame.maxY - 100 }
        for _ in 0..<16 where !shown() {
            if element.exists && element.frame.midY < window.frame.midY {
                top.press(forDuration: 0.05, thenDragTo: middle, withVelocity: .slow, thenHoldForDuration: 0.3)
            } else {
                middle.press(forDuration: 0.05, thenDragTo: top, withVelocity: .slow, thenHoldForDuration: 0.3)
            }
        }
        XCTAssertTrue(element.isHittable)
    }

    private func keep(_ app: XCUIApplication, _ name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
