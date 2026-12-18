import XCTest

/// Owner fix: a reminder on «Сегодня» opens a short card, not the form; its «Редактировать» opens the form of
/// «Напоминания» (owner fix 07.12, in place of «Открыть в „Напоминаниях“»).
/// Both designs, light and dark («Полночь», «Вечер»), AX5. Screenshots are kept for review.
final class ReminderCardUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    private func launch(_ design: String, _ theme: String, _ size: String, extra: [String] = []) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-ryadom-ui-testing", "-ryadom-ui-sample", "-AppleLanguages", "(ru)", "-AppleLocale", "ru_BY",
                               "-ryadom.design", design, "-ryadom.theme", theme,
                               "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategory\(size)"] + extra
        app.launch()
        return app
    }

    func testTodayShowsTheCardAndRemindersEdit() {
        for (design, theme, size) in [("confident", "original", "L"), ("calmBank", "midnight", "L"),
                                      ("calmBank", "evening", "L"), ("confident", "evening", "AccessibilityXXXL"),
                                      ("calmBank", "original", "AccessibilityXXXL")] {
            let look = "\(design) \(theme) \(size)"
            let app = launch(design, theme, size)
            let tile = app.buttons["home-event"].firstMatch
            XCTAssertTrue(tile.waitForExistence(timeout: 5), look)
            for _ in 0..<8 where !tile.isHittable { app.swipeUp() }
            tile.tap()

            let title = app.staticTexts["event-card-title"]
            XCTAssertTrue(title.waitForExistence(timeout: 5), "\(look): the card opens")
            XCTAssertEqual(title.label, "Приём у врача", look)
            XCTAssertFalse(app.textFields["event-title"].exists, "\(look): not the form")
            XCTAssertFalse(app.buttons["Удалить напоминание"].exists, "\(look): nothing to delete here")
            let date = app.descendants(matching: .any)["event-card-date"].firstMatch
            XCTAssertTrue(date.label.contains("Завтра"), "\(look): \(date.label)")
            XCTAssertTrue(app.descendants(matching: .any)["event-card-person"].firstMatch.exists, look)
            sleep(1)
            keep(app, "card-\(design)-\(theme)-\(size)")

            let edit = app.buttons["event-card-edit"]
            XCTAssertFalse(app.buttons["event-card-open-reminders"].exists, "\(look): «Редактировать» took its place")
            if size == "L" {
                XCTAssertTrue(edit.isHittable, "\(look): the whole card shows without scrolling")
            } else {
                for _ in 0..<10 where !edit.isHittable { app.swipeUp() }
                keep(app, "card-end-\(design)-\(theme)-\(size)")
            }
            edit.tap()

            // The same form as in «Напоминания»; saving returns to «Сегодня» with the new title.
            let field = app.textFields["event-title"]
            XCTAssertTrue(field.waitForExistence(timeout: 5), "\(look): «Редактировать» opens the form")
            XCTAssertEqual(field.value as? String, "Приём у врача", look)
            field.tap()
            field.typeText(" и анализы")
            keep(app, "form-\(design)-\(theme)-\(size)")
            app.buttons["save-event"].tap()
            XCTAssertTrue(field.waitForNonExistence(timeout: 5), "\(look): saved")
            let row = app.buttons.matching(identifier: "home-event")
                .matching(NSPredicate(format: "label CONTAINS %@", "и анализы")).firstMatch
            XCTAssertTrue(row.waitForExistence(timeout: 5), "\(look): «Сегодня» shows the new title")
            for _ in 0..<8 where !row.isHittable { app.swipeUp() }
            row.tap()
            XCTAssertTrue(app.staticTexts["event-card-title"].waitForExistence(timeout: 5), look)
            XCTAssertTrue(app.staticTexts["event-card-title"].label.contains("и анализы"), look)
            app.terminate()
        }
    }

    /// Two reminders tomorrow at the same minute and one today: all three on «Сегодня», each opening its own card.
    func testEveryReminderOfTodayAndTomorrow() {
        for (design, theme, size) in [("confident", "original", "L"), ("calmBank", "evening", "L"),
                                      ("calmBank", "midnight", "AccessibilityXXXL"), ("confident", "original", "AccessibilityXXXL")] {
            let look = "\(design) \(theme) \(size)"
            let app = launch(design, theme, size, extra: ["-ryadom-ui-soon-events", "-ryadom.todayReminders", "all"])
            let rows = app.buttons.matching(identifier: "home-event")
            XCTAssertTrue(rows.firstMatch.waitForExistence(timeout: 5), look)
            for title in ["Позвонить в школу", "Приём у врача", "Забрать посылку"] {
                let row = rows.matching(NSPredicate(format: "label CONTAINS %@", title)).firstMatch
                XCTAssertTrue(row.exists, "\(look): \(title)")
            }
            XCTAssertEqual(rows.count, 3, "\(look): «Занятие в бассейне» on the 8th waits in «Напоминания»")
            XCTAssertTrue(app.buttons["home-shopping"].exists, "\(look): «Списки» stay")
            let parcel = rows.matching(NSPredicate(format: "label CONTAINS %@", "Забрать посылку")).firstMatch
            for _ in 0..<10 where !parcel.isHittable { app.swipeUp() }
            keep(app, "soon-\(design)-\(theme)-\(size)")
            parcel.tap()
            XCTAssertTrue(app.staticTexts["event-card-title"].waitForExistence(timeout: 5), look)
            XCTAssertEqual(app.staticTexts["event-card-title"].label, "Забрать посылку", look)
            XCTAssertFalse(app.textFields["event-title"].exists, "\(look): the card, not the form")
            app.terminate()
        }
    }

    /// «За день» for a reminder 23 hours away: the form says the time has passed before saving, saves without an
    /// alert, and the notification moves to the reminder itself («Во время события»).
    func testPassedNotificationTimeIsSaidInTheForm() {
        let app = launch("confident", "original", "L", extra: ["-ryadom-ui-event-soon"])
        app.tabBars.buttons.element(boundBy: 2).tap()
        let row = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Звонок бабушке")).firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 5))
        openForm(row, in: app)
        let picker = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Когда уведомить")).firstMatch
        for _ in 0..<6 where !picker.isHittable { app.swipeUp() }
        picker.tap()
        let dayBefore = app.buttons["За день"].firstMatch
        XCTAssertTrue(dayBefore.waitForExistence(timeout: 5))
        dayBefore.tap()
        let hint = app.descendants(matching: .any)["event-notification-hint"].firstMatch
        XCTAssertTrue(hint.waitForExistence(timeout: 5), "Said before saving")
        XCTAssertTrue(hint.label.contains("уже прошло"), hint.label)
        keep(app, "passed-hint")
        app.buttons["save-event"].tap()
        XCTAssertTrue(app.textFields["event-title"].waitForNonExistence(timeout: 5), "Saved and closed")
        XCTAssertEqual(app.alerts.count, 0, "No alert after saving")

        openForm(row, in: app)
        for _ in 0..<6 where !picker.isHittable { app.swipeUp() }
        XCTAssertTrue(picker.label.contains("Во время события") || (picker.value as? String ?? "").contains("Во время события"),
                      "The notification is at the reminder itself: \(picker.label) \(picker.value ?? "")")
        XCTAssertFalse(hint.exists, "Nothing left to say once it is at the reminder")
    }

    private func keep(_ app: XCUIApplication, _ name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    /// A row in «Напоминания» opens its card; the form is behind «Редактировать».
    private func openForm(_ row: XCUIElement, in app: XCUIApplication) {
        row.scrolledIntoView(in: app)
        row.tap()
        let edit = app.buttons["event-card-edit"]
        XCTAssertTrue(edit.waitForExistence(timeout: 5), "The card")
        edit.scrolledIntoView(in: app)
        edit.tap()
        XCTAssertTrue(app.textFields["event-title"].waitForExistence(timeout: 5), "The form")
    }
}
