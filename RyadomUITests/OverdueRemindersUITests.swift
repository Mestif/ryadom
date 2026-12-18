import XCTest

/// Audit 3, item 1, with the owner's correction: by default a reminder simply passes — nothing on «Сегодня», folded
/// «Прошедшие» under the upcoming ones in «Напоминания», each opening its card. With «Отмечать выполнение» one not
/// marked done goes first on «Сегодня», «Не выполнено · вчера, 16:30», and stays in «Просрочено» until done.
/// Screenshots are kept for review.
final class OverdueRemindersUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    private func launch(_ design: String, _ theme: String, _ size: String, style: String = "stack",
                        tracks: Bool? = true) -> XCUIApplication {
        let app = XCUIApplication()
        // No argument: the setting as saved (off after the UI-testing reset), so the switch can change it.
        let tracking = tracks.map { ["-ryadom.reminderTracking", $0 ? "YES" : "NO"] } ?? []
        app.launchArguments = ["-ryadom-ui-testing", "-ryadom-ui-sample", "-ryadom-ui-overdue-event"] + tracking + [
                               "-AppleLanguages", "(ru)", "-AppleLocale", "ru_BY", "-ryadom.todayReminders", style,
                               "-ryadom.design", design, "-ryadom.theme", theme,
                               "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategory\(size)"]
        app.launch()
        return app
    }

    private let looks = [("confident", "original", "L"), ("calmBank", "evening", "L"), ("confident", "midnight", "L"),
                         ("calmBank", "original", "AccessibilityXXXL")]

    func testOverdueGoesFirstOnTodayAndDoneTakesItAway() {
        for (design, theme, size) in looks {
            let look = "\(design) \(theme) \(size)"
            let app = launch(design, theme, size)
            let overdue = app.buttons["home-event-overdue"]
            XCTAssertTrue(overdue.waitForExistence(timeout: 5), look)
            for _ in 0..<8 where !overdue.isHittable { app.swipeUp() }
            XCTAssertTrue(overdue.label.contains("Не выполнено · вчера, 16:30"), "\(look): \(overdue.label)")
            XCTAssertTrue(overdue.label.contains("Оплатить кружок"), look)
            XCTAssertTrue(app.buttons["home-events-expand"].exists, "\(look): first in the stack, the upcoming one under «+1»")
            XCTAssertTrue(app.staticTexts["Напоминания и списки"].exists, "\(look): no «дела» in the heading")
            keep(app, "today-\(design)-\(theme)-\(size)")
            overdue.tap()

            let title = app.staticTexts["event-card-title"]
            XCTAssertTrue(title.waitForExistence(timeout: 5), look)
            XCTAssertEqual(title.label, "Оплатить кружок", look)
            let done = app.buttons["event-card-done"]
            for _ in 0..<10 where !done.isHittable { app.swipeUp() }
            XCTAssertTrue(app.buttons["event-card-edit"].exists, look)
            keep(app, "card-\(design)-\(theme)-\(size)")
            done.tap()
            XCTAssertTrue(title.waitForNonExistence(timeout: 5), look)
            XCTAssertTrue(overdue.waitForNonExistence(timeout: 5), "\(look): done, gone from «Сегодня»")
            XCTAssertTrue(app.buttons.matching(identifier: "home-event").firstMatch.exists, "\(look): the upcoming one stays")
            app.terminate()
        }
    }

    func testRemindersKeepItInOverdueUntilDone() {
        for (design, theme, size) in looks {
            let look = "\(design) \(theme) \(size)"
            let app = launch(design, theme, size, style: "all")
            app.tabBars.buttons.element(boundBy: 2).tap()
            let heading = app.descendants(matching: .any)["overdue-events-heading"].firstMatch
            XCTAssertTrue(heading.waitForExistence(timeout: 5), look)
            let row = app.buttons["overdue-event"]
            row.scrolledIntoView(in: app)
            XCTAssertTrue(row.label.contains("Оплатить кружок"), "\(look): \(row.label)")
            XCTAssertTrue(row.label.contains("Не выполнено · вчера, 16:30"), "\(look): \(row.label)")
            keep(app, "reminders-\(design)-\(theme)-\(size)")
            // A list builds the rows on screen only: at AX5 the heading below may not be built yet.
            let upcoming = app.staticTexts["Предстоящие напоминания"]
            if heading.exists, upcoming.exists {
                XCTAssertLessThan(heading.frame.minY, upcoming.frame.minY, "\(look): «Просрочено» above")
            }
            for _ in 0..<6 where !upcoming.exists { app.swipeUp(velocity: .slow) }
            XCTAssertTrue(upcoming.exists, "\(look): «напоминания», not «дела»")
            row.scrolledIntoView(in: app)
            for _ in 0..<6 where !row.isHittable { app.swipeDown(velocity: .slow) }

            // A tap is the card, as on «Сегодня»; its «Выполнено» takes it out of «Просрочено».
            row.tap()
            XCTAssertTrue(app.staticTexts["event-card-title"].waitForExistence(timeout: 5), "\(look): the card")
            XCTAssertFalse(app.textFields["event-title"].exists, "\(look): not the form")
            let complete = app.buttons["event-card-done"]
            for _ in 0..<10 where !complete.isHittable { app.swipeUp() }
            XCTAssertTrue(complete.isHittable, look)
            complete.tap()
            XCTAssertTrue(heading.waitForNonExistence(timeout: 5), "\(look): «Просрочено» is gone")
            app.terminate()
        }
    }

    /// By default: nothing past on «Сегодня»; «Прошедшие · 1» folded under the upcoming ones, a tap shows the reminder
    /// without the warning, and it opens the card.
    func testByDefaultRemindersSimplyPass() {
        for (design, theme, size) in looks {
            let look = "\(design) \(theme) \(size)"
            let app = launch(design, theme, size, tracks: false)
            let rows = app.buttons.matching(identifier: "home-event")
            XCTAssertTrue(rows.firstMatch.waitForExistence(timeout: 5), look)
            XCTAssertFalse(app.buttons["home-event-overdue"].exists, "\(look): no past reminder on «Сегодня»")
            XCTAssertFalse(rows.matching(NSPredicate(format: "label CONTAINS %@", "Оплатить кружок")).firstMatch.exists, look)
            keep(app, "default-today-\(design)-\(theme)-\(size)")

            app.tabBars.buttons.element(boundBy: 2).tap()
            let past = app.buttons["past-events-heading"]
            past.scrolledIntoView(in: app)
            XCTAssertTrue(past.isHittable, look)
            XCTAssertFalse(app.descendants(matching: .any)["overdue-events-heading"].firstMatch.exists, "\(look): no «Просрочено»")
            XCTAssertTrue(past.label.contains("Прошедшие"), "\(look): \(past.label)")
            XCTAssertTrue(past.label.contains("1"), "\(look): the count: \(past.label)")
            XCTAssertFalse(app.buttons["past-event"].exists, "\(look): folded")
            let upcoming = app.staticTexts["Предстоящие напоминания"]
            if upcoming.exists {
                XCTAssertLessThan(upcoming.frame.minY, past.frame.minY, "\(look): under the upcoming ones")
            }
            keep(app, "default-folded-\(design)-\(theme)-\(size)")
            past.tap()
            let row = app.buttons["past-event"]
            XCTAssertTrue(row.waitForExistence(timeout: 5), "\(look): unfolded")
            row.scrolledIntoView(in: app)
            XCTAssertTrue(row.label.contains("Оплатить кружок"), "\(look): \(row.label)")
            XCTAssertFalse(row.label.contains("Не выполнено"), "\(look): no call to mark it: \(row.label)")
            keep(app, "default-past-\(design)-\(theme)-\(size)")
            row.tap()
            let title = app.staticTexts["event-card-title"]
            XCTAssertTrue(title.waitForExistence(timeout: 5), "\(look): the card")
            XCTAssertEqual(title.label, "Оплатить кружок", look)
            XCTAssertFalse(app.textFields["event-title"].exists, "\(look): the card, not the form")
            app.terminate()
        }
    }

    /// «Отмечать выполнение» in «Настройки → Уведомления», off by default; on, the overdue one is back on «Сегодня».
    func testTheSettingTurnsMarkingOn() {
        let app = launch("confident", "original", "L", tracks: nil)
        app.buttons["open-settings"].tap()
        let toggle = app.switches["reminder-track-done"]
        for _ in 0..<12 where !toggle.isHittable { app.swipeUp() }
        XCTAssertTrue(toggle.isHittable)
        XCTAssertEqual(toggle.value as? String, "0", "Off by default")
        toggle.switches.firstMatch.exists ? toggle.switches.firstMatch.tap() : toggle.tap()
        XCTAssertEqual(toggle.value as? String, "1")
        keep(app, "setting-on")
        app.buttons["close-settings"].tap()
        XCTAssertTrue(app.buttons["home-event-overdue"].waitForExistence(timeout: 5), "The overdue one goes first")
        app.terminate()
    }

    private func keep(_ app: XCUIApplication, _ name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
