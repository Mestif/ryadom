import XCTest

/// The «Вечер» theme: the four tabs in both designs, the sheets and forms, an empty journal, onboarding and AX5.
/// Screenshots are kept for review.
final class EveningThemeUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    private func launch(_ extra: [String], design: String = "confident", size: String = "L") -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-ryadom-ui-testing", "-AppleLanguages", "(ru)", "-AppleLocale", "ru_BY",
                               "-ryadom.theme", "evening", "-ryadom.design", design,
                               "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategory\(size)"] + extra
        app.launch()
        return app
    }

    /// «Сегодня», «Финансы», «Напоминания» and «Списки» in both designs.
    func testFourTabsInBothDesigns() {
        for design in ["confident", "calmBank"] {
            let app = launch(["-ryadom-ui-sample", "-ryadom-ui-recurring"], design: design)
            XCTAssertTrue(app.buttons["quick-expense"].firstMatch.waitForExistence(timeout: 5))
            keep(app, "1-today-\(design)")
            app.swipeUp()
            keep(app, "1-today-lower-\(design)")
            for (index, name) in [(1, "finance"), (2, "reminders"), (3, "lists")] {
                app.tabBars.buttons.element(boundBy: index).tap()
                sleep(1)
                keep(app, "1-\(name)-\(design)")
            }
            app.terminate()
        }
    }

    /// The theme in «Внешний вид», the operation card, the expense form and the list editor.
    func testSettingsSheetsAndForms() {
        let app = launch(["-ryadom-ui-sample"])
        app.buttons["open-settings"].tap()
        let appearance = app.buttons["open-appearance"]
        for _ in 0..<10 where !appearance.isHittable { app.swipeUp() }
        appearance.tap()
        let evening = app.buttons["theme-evening"]
        XCTAssertTrue(evening.waitForExistence(timeout: 5))
        XCTAssertTrue(evening.isSelected, "«Вечер» is the chosen theme")
        XCTAssertTrue(evening.label.contains("Вечер"), evening.label)
        keep(app, "2-appearance")
        app.terminate()

        let again = launch(["-ryadom-ui-sample"])
        let operation = again.buttons.matching(identifier: "today-operation").firstMatch
        XCTAssertTrue(operation.waitForExistence(timeout: 5))
        for _ in 0..<6 where !operation.isHittable { again.swipeUp() }
        operation.tap()
        XCTAssertTrue(again.buttons["operation-card-edit"].waitForExistence(timeout: 5))
        sleep(1)
        keep(again, "2-operation-card")
        again.buttons["close-operation-card"].tap()
        for _ in 0..<6 where !again.buttons["quick-expense"].firstMatch.isHittable { again.swipeDown() }
        again.buttons["quick-expense"].firstMatch.tap()
        XCTAssertTrue(again.textFields["entry-amount"].waitForExistence(timeout: 5))
        keep(again, "2-expense-form")
    }

    /// A new phone: onboarding, then the empty «Сегодня».
    func testOnboardingAndEmptyStates() {
        let app = launch(["-ryadom-ui-onboarding"])
        let next = app.buttons["onboarding-next"]
        XCTAssertTrue(next.waitForExistence(timeout: 5))
        keep(app, "3-onboarding")
        app.terminate()

        let empty = launch([])
        XCTAssertTrue(empty.descendants(matching: .any)["empty-today-operations"].firstMatch.waitForExistence(timeout: 5))
        keep(empty, "3-empty-today")
        empty.tabBars.buttons.element(boundBy: 3).tap()
        sleep(1)
        keep(empty, "3-empty-lists")
    }

    /// The largest text: «Сегодня» and «Финансы» still show the card and its button.
    func testLargestText() {
        for design in ["confident", "calmBank"] {
            let app = launch(["-ryadom-ui-sample"], design: design, size: "AccessibilityXXXL")
            let expense = app.buttons["quick-expense"].firstMatch
            XCTAssertTrue(expense.waitForExistence(timeout: 5))
            keep(app, "4-ax5-today-\(design)")
            app.tabBars.buttons.element(boundBy: 1).tap()
            sleep(1)
            keep(app, "4-ax5-finance-\(design)")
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
