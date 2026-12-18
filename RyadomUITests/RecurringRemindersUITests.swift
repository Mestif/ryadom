import XCTest

/// Audit 3, item 5: a reminder made in the form «Каждый год» and «Весь день», one «Каждую неделю» on two days, and
/// «Удалить» of a repeating one asking «Только это» or «Все повторы». Screenshots are kept for review.
final class RecurringRemindersUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    private func launch(_ design: String = "confident", _ theme: String = "original", _ size: String = "L",
                        extra: [String] = []) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-ryadom-ui-testing", "-ryadom-ui-sample", "-AppleLanguages", "(ru)", "-AppleLocale", "ru_BY",
                               "-ryadom.design", design, "-ryadom.theme", theme,
                               "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategory\(size)"] + extra
        app.launch()
        app.tabBars.buttons.element(boundBy: 2).tap()
        return app
    }

    private func newReminder(_ title: String, in app: XCUIApplication) {
        let add = app.buttons["new-event"].firstMatch
        add.shows(within: UIWait.launch)
        add.scrolledIntoView(in: app)
        add.tap()
        let field = app.textFields["event-title"]
        field.shows()
        field.tap()
        field.typeText(title)
    }

    /// Picks «Повторять» in the form: a menu, or a list at accessibility sizes.
    private func choose(_ option: String, in app: XCUIApplication) {
        let picker = app.buttons["event-repeat"].firstMatch
        for _ in 0..<6 where !picker.isHittable { app.swipeUp() }
        picker.tap()
        let choice = app.buttons[option].firstMatch
        choice.shows()
        choice.tap()
    }

    func testYearlyAllDayReminder() {
        for (design, theme, size) in [("confident", "original", "L"), ("calmBank", "midnight", "L")] {
            let look = "\(design) \(theme) \(size)"
            let app = launch(design, theme, size)
            newReminder("День рождения мамы", in: app)
            let allDay = app.switches["event-all-day"].firstMatch
            allDay.shows(look)
            // The keyboard of the title may take the first tap; the switch is at the right of its row.
            for _ in 0..<3 where allDay.value as? String != "1" {
                allDay.coordinate(withNormalizedOffset: CGVector(dx: 0.92, dy: 0.5)).tap()
                _ = allDay.waitForExistence(timeout: 1)
            }
            XCTAssertEqual(allDay.value as? String, "1", look)
            choose("Каждый год", in: app)
            let summary = app.descendants(matching: .any)["event-repeat-summary"].firstMatch
            summary.shows(look)
            XCTAssertTrue(summary.label.hasPrefix("Каждый год, "), "\(look): \(summary.label)")
            keep(app, "yearly-form-\(design)-\(theme)-\(size)")
            app.buttons["save-event"].tap()
            app.textFields["event-title"].goes(look)

            let row = app.buttons.matching(identifier: "calendar-event")
                .matching(NSPredicate(format: "label CONTAINS %@", "День рождения мамы")).firstMatch
            row.shows(look)
            row.scrolledIntoView(in: app)
            XCTAssertTrue(row.label.contains("Весь день"), "\(look): \(row.label)")
            XCTAssertTrue(row.label.contains("каждый год"), "\(look): \(row.label)")
            keep(app, "yearly-row-\(design)-\(theme)-\(size)")
            row.tap()
            let repeatRow = app.descendants(matching: .any)["event-card-repeat"].firstMatch
            repeatRow.shows(look)
            XCTAssertTrue(repeatRow.label.contains("Каждый год"), "\(look): \(repeatRow.label)")
            XCTAssertTrue(app.descendants(matching: .any)["event-card-date"].firstMatch.label.contains("Весь день"), look)
            keep(app, "yearly-card-\(design)-\(theme)-\(size)")
            app.terminate()
        }
    }

    func testWeeklyOnTwoDaysAndDeletingOnlyThisTime() {
        let app = launch()
        newReminder("Бассейн", in: app)
        choose("Каждую неделю", in: app)
        // The day of the reminder is chosen already; Monday and Thursday added, the reminder's own day taken off
        // unless it is one of them.
        let monday = app.buttons["event-weekday-2"]
        let thursday = app.buttons["event-weekday-5"]
        monday.shows()
        for day in [monday, thursday] where !day.isSelected { day.tap() }
        for day in [1, 3, 4, 6, 7] {
            let button = app.buttons["event-weekday-\(day)"]
            if button.isSelected { button.tap() }
        }
        let summary = app.descendants(matching: .any)["event-repeat-summary"].firstMatch
        XCTAssertTrue(summary.label.hasPrefix("Каждую неделю: "), summary.label)
        XCTAssertTrue(summary.label.localizedCaseInsensitiveContains("пн") && summary.label.localizedCaseInsensitiveContains("чт"),
                      summary.label)
        keep(app, "weekly-form")
        app.buttons["save-event"].tap()
        app.textFields["event-title"].goes()

        let row = app.buttons.matching(identifier: "calendar-event")
            .matching(NSPredicate(format: "label CONTAINS %@", "Бассейн")).firstMatch
        row.shows()
        row.scrolledIntoView(in: app)
        XCTAssertTrue(row.label.contains("каждую неделю"), row.label)
        let before = row.label
        keep(app, "weekly-row")

        // «Удалить» asks; «Только это» moves it to its next day, «Отменить» brings this one back.
        let delete = app.buttons["Удалить"].firstMatch
        for _ in 0..<3 {
            row.scrolledIntoView(in: app)
            row.swipeLeft()
            if delete.waitForExistence(timeout: 2), delete.isHittable { break }
        }
        delete.tap()
        let onlyThis = app.buttons["delete-occurrence"].firstMatch
        onlyThis.shows()
        XCTAssertTrue(app.buttons["delete-series"].firstMatch.exists)
        keep(app, "weekly-delete")
        onlyThis.tap()
        // «Отменить» lives 3 s: one look at the row, then the tap.
        let undo = app.buttons["undo-deletion"]
        undo.shows()
        let moved = app.buttons.matching(identifier: "calendar-event")
            .matching(NSPredicate(format: "label CONTAINS %@", "Бассейн")).firstMatch
        let movedLabel = moved.exists ? moved.label : nil
        undo.tap()
        XCTAssertNotNil(movedLabel, "The series stays")
        XCTAssertNotEqual(movedLabel, before, "At its next day")
        let back = app.buttons.matching(identifier: "calendar-event").matching(NSPredicate(format: "label == %@", before)).firstMatch
        back.shows("This time back")
    }

    /// «Повторяющиеся напоминания» off: the form has no «Повторять».
    func testTheSettingHidesRepeat() {
        let app = launch(extra: ["-ryadom.eventRecurrence", "NO"])
        newReminder("Без повтора", in: app)
        XCTAssertTrue(app.switches["event-all-day"].firstMatch.exists)
        XCTAssertFalse(app.buttons["event-repeat"].exists)
    }

    private func keep(_ app: XCUIApplication, _ name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
