import XCTest

/// Owner fix 07.12: a tap on a reminder notification opens the reminder's card (as on «Сегодня»), not the form, and
/// the card has «Выполнено». «Повторять, пока не выполнено» (off by default) and its interval in «Настройки → Уведомления».
/// The tap comes through the same ReminderOpenRequest path the notification delegate uses.
final class ReminderNotificationUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    private func launch(_ design: String, _ theme: String, _ size: String, extra: [String] = []) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-ryadom-ui-testing", "-ryadom-ui-sample", "-AppleLanguages", "(ru)", "-AppleLocale", "ru_BY",
                               "-ryadom.design", design, "-ryadom.theme", theme, "-ryadom.todayReminders", "all",
                               "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategory\(size)"] + extra
        app.launch()
        return app
    }

    func testNotificationTapOpensTheCardAndDoneFinishesIt() {
        for (design, theme, size) in [("confident", "original", "L"), ("calmBank", "evening", "L"),
                                      ("confident", "midnight", "AccessibilityXXXL")] {
            let look = "\(design) \(theme) \(size)"
            let app = launch(design, theme, size, extra: ["-ryadom-ui-notification-tap"])
            let title = app.staticTexts["event-card-title"]
            XCTAssertTrue(title.waitForExistence(timeout: UIWait.launch), "\(look): the card opens")
            XCTAssertFalse(app.textFields["event-title"].exists, "\(look): the card, not the form")
            let name = title.label
            let done = app.buttons["event-card-done"]
            for _ in 0..<10 where !done.isHittable { app.swipeUp() }
            XCTAssertTrue(done.isHittable, look)
            sleep(1)
            keep(app, "card-\(design)-\(theme)-\(size)")
            done.tap()
            XCTAssertTrue(title.waitForNonExistence(timeout: 5), "\(look): the card closes")
            let row = app.buttons.matching(identifier: "home-event").matching(NSPredicate(format: "label CONTAINS %@", name)).firstMatch
            XCTAssertTrue(row.waitForNonExistence(timeout: 5), "\(look): «\(name)» is done and leaves «Сегодня»")
            keep(app, "done-\(design)-\(theme)-\(size)")
            app.terminate()
        }
    }

    func testRepeatSettings() {
        for (design, theme, size) in [("confident", "original", "L"), ("calmBank", "evening", "L"),
                                      ("confident", "original", "AccessibilityXXXL")] {
            let look = "\(design) \(theme) \(size)"
            let app = launch(design, theme, size)
            app.buttons["open-settings"].tap()
            let toggle = app.switches["reminder-repeat"]
            for _ in 0..<12 where !toggle.isHittable { app.swipeUp() }
            XCTAssertTrue(toggle.isHittable, look)
            XCTAssertEqual(toggle.value as? String, "0", "\(look): off by default, one notification")
            let interval = app.descendants(matching: .any)["reminder-repeat-interval"].firstMatch
            XCTAssertFalse(interval.exists, "\(look): no interval while off")
            flip(toggle, to: "1", in: app)
            XCTAssertEqual(toggle.value as? String, "1", look)
            XCTAssertTrue(interval.waitForExistence(timeout: 3), look)
            if size == "L" {
                XCTAssertTrue(app.segmentedControls["reminder-repeat-interval"].buttons["15 мин"].isSelected, look)
                app.segmentedControls["reminder-repeat-interval"].buttons["30 мин"].tap()
                XCTAssertTrue(app.segmentedControls["reminder-repeat-interval"].buttons["30 мин"].isSelected, look)
            }
            app.swipeUp(velocity: .slow)
            for _ in 0..<4 where !toggle.isHittable { app.swipeDown(velocity: .slow) }
            keep(app, "settings-\(design)-\(theme)-\(size)")
            flip(toggle, to: "0", in: app)
            XCTAssertEqual(toggle.value as? String, "0", look)
            XCTAssertTrue(interval.waitForNonExistence(timeout: 3), look)
            app.terminate()
        }
    }

    /// The switch's own knob when there is one. Under the status bar and the page's top edge a tap goes to them
    /// even when the switch counts as hittable, so it is brought down first; a lost tap is tried again.
    private func flip(_ toggle: XCUIElement, to value: String, in app: XCUIApplication) {
        for _ in 0..<3 where toggle.value as? String != value {
            for _ in 0..<4 where !toggle.isHittable || toggle.frame.minY < 140 { app.swipeDown(velocity: .slow) }
            toggle.switches.firstMatch.exists ? toggle.switches.firstMatch.tap() : toggle.tap()
            let changed = XCTNSPredicateExpectation(predicate: NSPredicate(format: "value == %@", value), object: toggle)
            _ = XCTWaiter().wait(for: [changed], timeout: 2)
        }
    }

    private func keep(_ app: XCUIApplication, _ name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
