import XCTest

/// Owner fix: «Напоминания» and «Списки» on «Сегодня» as thin plates; reminders folded into a stack like an inbox,
/// or all of the day at once, as chosen in «Внешний вид». Screenshots are kept for review.
final class TodayRemindersUITests: XCTestCase {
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

    private let looks = [("confident", "original", "L"), ("calmBank", "original", "L"), ("confident", "evening", "L"),
                         ("calmBank", "evening", "L"), ("confident", "evening", "AccessibilityXXXL"),
                         ("calmBank", "original", "AccessibilityXXXL")]

    /// Three reminders tomorrow: folded, one row and «+2»; «+2» shows all three, the heading folds them again, and a
    /// row opens the reminder's card.
    func testThreeOfOneDayFoldIntoAStack() {
        for (design, theme, size) in looks {
            let look = "\(design) \(theme) \(size)"
            let app = launch(design, theme, size, extra: ["-ryadom-ui-day-events", "-ryadom.todayReminders", "stack"])
            let rows = app.buttons.matching(identifier: "home-event")
            XCTAssertTrue(rows.firstMatch.waitForExistence(timeout: 5), look)
            let expand = app.buttons["home-events-expand"]
            for _ in 0..<10 where !expand.isHittable { app.swipeUp() }
            XCTAssertEqual(rows.count, 1, "\(look): folded, one row")
            XCTAssertTrue(rows.firstMatch.label.contains("Приём у врача"), "\(look): the nearest one: \(rows.firstMatch.label)")
            XCTAssertTrue(expand.label.contains("2"), "\(look): \(expand.label)")
            XCTAssertGreaterThanOrEqual(expand.frame.height, 44, look)
            XCTAssertTrue(app.buttons["home-shopping"].exists, "\(look): «Списки» stay")
            keep(app, "folded-\(design)-\(theme)-\(size)")

            expand.tap()
            XCTAssertTrue(rows.element(boundBy: 2).waitForExistence(timeout: 5), "\(look): unfolded")
            XCTAssertEqual(rows.count, 3, look)
            for title in ["Приём у врача", "Забрать посылку", "Позвонить в школу"] {
                XCTAssertTrue(rows.matching(NSPredicate(format: "label CONTAINS %@", title)).firstMatch.exists, "\(look): \(title)")
            }
            XCTAssertFalse(expand.exists, look)
            sleep(1)
            keep(app, "unfolded-\(design)-\(theme)-\(size)")

            let parcel = rows.matching(NSPredicate(format: "label CONTAINS %@", "Забрать посылку")).firstMatch
            for _ in 0..<10 where !parcel.isHittable { app.swipeUp() }
            parcel.tap()
            let title = app.staticTexts["event-card-title"]
            XCTAssertTrue(title.waitForExistence(timeout: 5), "\(look): the card opens")
            XCTAssertEqual(title.label, "Забрать посылку", look)
            XCTAssertFalse(app.textFields["event-title"].exists, "\(look): the card, not the form")
            app.buttons["close-event-card"].tap()
            XCTAssertTrue(title.waitForNonExistence(timeout: 5), look)

            let heading = app.buttons["home-events-heading"]
            // At AX5 the heading can be hittable yet under the navigation bar: pull it well into view.
            for _ in 0..<10 where !heading.isHittable || heading.frame.minY < 160 { app.swipeDown() }
            heading.tap()
            XCTAssertTrue(expand.waitForExistence(timeout: 5), "\(look): folded again")
            XCTAssertEqual(rows.count, 1, look)
            app.terminate()
        }
    }

    /// «Все на день» in «Внешний вид»: all three at once, no stack. The choice stays on the phone, so the test puts
    /// «Стопкой» back at the end.
    func testAllOfTheDayFromSettings() {
        let app = launch("confident", "original", "L", extra: ["-ryadom-ui-day-events"])
        XCTAssertTrue(app.buttons.matching(identifier: "home-event").firstMatch.waitForExistence(timeout: 5))
        let style = app.segmentedControls["today-reminders-style"]
        func openAppearance() {
            app.buttons["open-settings"].tap()
            let appearance = app.buttons["open-appearance"]
            for _ in 0..<10 where !appearance.isHittable { app.swipeUp() }
            appearance.tap()
            for _ in 0..<10 where !style.isHittable { app.swipeUp() }
        }
        openAppearance()
        if !style.buttons["Стопкой"].isSelected { style.buttons["Стопкой"].tap() }
        style.buttons["Все на день"].tap()
        keep(app, "setting")
        app.navigationBars.buttons.firstMatch.tap()
        app.buttons["close-settings"].tap()

        let rows = app.buttons.matching(identifier: "home-event")
        XCTAssertTrue(rows.element(boundBy: 2).waitForExistence(timeout: 5))
        XCTAssertEqual(rows.count, 3)
        XCTAssertFalse(app.buttons["home-events-expand"].exists)
        openAppearance()
        style.buttons["Стопкой"].tap()
        app.navigationBars.buttons.firstMatch.tap()
        app.buttons["close-settings"].tap()
        XCTAssertTrue(app.buttons["home-events-expand"].waitForExistence(timeout: 5), "Back to the stack")
        app.terminate()

        for (design, theme, size) in looks where size != "L" || theme == "evening" {
            let look = "\(design) \(theme) \(size)"
            let again = launch(design, theme, size, extra: ["-ryadom-ui-day-events", "-ryadom.todayReminders", "all"])
            let rows = again.buttons.matching(identifier: "home-event")
            XCTAssertTrue(rows.firstMatch.waitForExistence(timeout: 5), look)
            XCTAssertEqual(rows.count, 3, look)
            XCTAssertFalse(again.buttons["home-events-expand"].exists, look)
            for _ in 0..<10 where !again.buttons["home-shopping"].isHittable { again.swipeUp() }
            keep(again, "all-\(design)-\(theme)-\(size)")
            again.terminate()
        }
    }

    /// One reminder ahead: one thin row, no stack; «Списки» a thin plate with its name and «Осталось».
    func testOneReminderAndTheListAreThinRows() {
        for (design, theme, size) in [("confident", "original", "L"), ("calmBank", "evening", "L")] {
            let look = "\(design) \(theme) \(size)"
            let app = launch(design, theme, size, extra: ["-ryadom.todayReminders", "stack"])
            let rows = app.buttons.matching(identifier: "home-event")
            XCTAssertTrue(rows.firstMatch.waitForExistence(timeout: 5), look)
            XCTAssertEqual(rows.count, 1, look)
            XCTAssertFalse(app.buttons["home-events-expand"].exists, look)
            XCTAssertLessThanOrEqual(rows.firstMatch.frame.height, 60, look)
            let list = app.buttons["home-shopping"]
            for _ in 0..<10 where !list.isHittable { app.swipeUp() }
            XCTAssertTrue(list.label.contains("Осталось") || list.label.contains("Всё куплено"), "\(look): \(list.label)")
            XCTAssertLessThanOrEqual(list.frame.height, 60, "\(look): thin")
            XCTAssertGreaterThanOrEqual(list.frame.height, 44, look)
            keep(app, "one-\(design)-\(theme)-\(size)")
            app.terminate()
        }
    }

    private func keep(_ app: XCUIApplication, _ name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
