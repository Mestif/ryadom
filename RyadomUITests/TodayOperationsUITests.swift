import XCTest

/// «Операции за сегодня» on «Сегодня» (owner fix), the onboarding «Далее» before it can be pressed (second audit,
/// task 12) and the header of «Строки карточки» under the sheet's bar (task 13). Screenshots are kept for review.
final class TodayOperationsUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    private func launch(_ extra: [String]) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-ryadom-ui-testing", "-AppleLanguages", "(ru)", "-AppleLocale", "ru_BY"] + extra
        app.launch()
        return app
    }

    /// Every operation of today, newest first, today's spending in the header; a new one goes on top.
    func testEveryOperationOfToday() {
        let app = launch(["-ryadom-ui-sample"])
        let rows = app.buttons.matching(identifier: "today-operation")
        XCTAssertTrue(rows.firstMatch.waitForExistence(timeout: 5))
        let before = rows.count
        XCTAssertGreaterThan(before, 0)
        // The sample puts «Подарок» yesterday (on the 1st of a month everything is clamped to today).
        if Calendar.current.component(.day, from: .now) > 1 {
            XCTAssertFalse(rows.matching(NSPredicate(format: "label CONTAINS %@", "Подарок")).firstMatch.exists,
                           "Yesterday's operations stay in the history")
        }
        let spent = app.descendants(matching: .any)["today-spent"].firstMatch
        XCTAssertTrue(spent.exists)

        for amount in ["3", "4", "5"] {
            app.buttons["quick-expense"].firstMatch.tap()
            let field = app.textFields["entry-amount"]
            XCTAssertTrue(field.waitForExistence(timeout: 5))
            field.tap()
            field.typeText(amount)
            app.buttons["category-transport"].firstMatch.tap()
            app.buttons["save-entry"].tap()
            XCTAssertTrue(field.waitForNonExistence(timeout: 5))
        }
        XCTAssertEqual(rows.count, before + 3, "Every one of today's operations, not the last few")
        XCTAssertTrue(rows.element(boundBy: 0).label.contains("5,00"), "Newest on top: \(rows.element(boundBy: 0).label)")
        keep(app, "1-today")

        rows.element(boundBy: 0).tap()
        XCTAssertTrue(app.buttons["operation-card-edit"].waitForExistence(timeout: 5), "A row opens the operation card")
    }

    /// Operations, but none today: one short line and «Добавить расход», never yesterday's.
    func testNoOperationsToday() {
        let app = launch(["-ryadom-ui-sample", "-ryadom-ui-nothing-today"])
        let empty = app.descendants(matching: .any)["empty-today-operations"].firstMatch
        XCTAssertTrue(empty.waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["today-operation"].exists)
        XCTAssertTrue(app.buttons["today-all-operations"].exists, "«Все» still leads to the history")
        keep(app, "2-none-today")
        app.buttons["empty-add-expense"].tap()
        XCTAssertTrue(app.textFields["entry-amount"].waitForExistence(timeout: 5))
    }

    /// «Далее» before a name: muted words on an outlined capsule, not pressable, in both designs, dark and AX5.
    func testOnboardingNextBeforeItCanBePressed() {
        for (design, theme, size) in [("confident", "original", "L"), ("calmBank", "original", "L"),
                                      ("confident", "midnight", "L"), ("calmBank", "coast", "AccessibilityXXXL")] {
            let app = launch(["-ryadom-ui-onboarding", "-ryadom.design", design, "-ryadom.theme", theme,
                              "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategory\(size)"])
            let next = app.buttons["onboarding-next"]
            XCTAssertTrue(next.waitForExistence(timeout: 5))
            next.tap()
            // The name step: «Далее» waits for a name.
            let name = app.textFields.firstMatch
            XCTAssertTrue(name.waitForExistence(timeout: 5))
            for _ in 0..<6 where !next.isHittable { app.swipeUp() }
            XCTAssertFalse(next.isEnabled, "\(design) \(theme) \(size)")
            keep(app, "3-next-off-\(design)-\(theme)-\(size)")
            name.tap()
            name.typeText("Аня")
            XCTAssertTrue(next.isEnabled)
            keep(app, "3-next-on-\(design)-\(theme)-\(size)")
            app.terminate()
        }
    }

    /// «Внешний вид → Карточка финансов» scrolled a little at a time: the section titles pass under the bar.
    func testCardSetupHeaderUnderTheBar() {
        let app = launch(["-ryadom-ui-sample"])
        app.buttons["open-settings"].tap()
        let appearance = app.buttons["open-appearance"]
        for _ in 0..<10 where !appearance.isHittable { app.swipeUp() }
        appearance.tap()
        let setup = app.buttons["open-finance-card-setup"]
        for _ in 0..<10 where !setup.isHittable { app.swipeUp() }
        setup.tap()
        let header = app.staticTexts["Строки карточки"]
        XCTAssertTrue(header.waitForExistence(timeout: 5))
        let window = app.windows.firstMatch
        for step in 1...8 {
            window.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.7))
                .press(forDuration: 0.05, thenDragTo: window.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.58)),
                       withVelocity: .slow, thenHoldForDuration: 0.4)
            keep(app, "4-setup-\(step)")
        }
    }

    private func keep(_ app: XCUIApplication, _ name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
