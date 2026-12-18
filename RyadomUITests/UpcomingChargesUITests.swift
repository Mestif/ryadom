import XCTest

/// «Ближайшие списания» on «Финансы» with the templates of `-ryadom-ui-recurring`: a weekly charge in euros from
/// tomorrow, «Интернет» in 3 days and «Музыка» in 10; a paused expense and an income are left out.
final class UpcomingChargesUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    private func launch(_ extra: [String] = []) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-ryadom-ui-testing", "-ryadom-ui-sample", "-AppleLanguages", "(ru)"] + extra
        app.launch()
        app.tabBars.buttons.element(boundBy: 1).tap()
        XCTAssertTrue(app.staticTexts["expense-period-date"].waitForExistence(timeout: 5))
        return app
    }

    func testHiddenWithoutRecurringPayments() {
        let app = launch()
        XCTAssertTrue(app.buttons["operation-summary-home"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.descendants(matching: .any)["upcoming-charges"].exists)
    }

    func testNearestChargesOpenTheirTemplate() {
        let app = launch(["-ryadom-ui-recurring"])
        let block = app.descendants(matching: .any)["upcoming-charges"].firstMatch
        XCTAssertTrue(block.waitForExistence(timeout: 5))
        let rows = app.buttons.matching(identifier: "upcoming-charge")
        XCTAssertEqual(rows.count, 5)
        XCTAssertTrue(rows.element(boundBy: 0).label.contains("Облако"))
        XCTAssertTrue(rows.element(boundBy: 0).label.contains("завтра"))
        XCTAssertTrue(rows.element(boundBy: 1).label.contains("Интернет"))
        XCTAssertTrue(rows.element(boundBy: 1).label.contains("через 3 дня"))
        XCTAssertTrue(rows.element(boundBy: 1).label.contains("25,00 BYN"), "Amounts stay visible in the app")
        for row in rows.allElementsBoundByIndex {
            XCTAssertFalse(row.label.contains("Здоровье"), "A paused payment is not coming")
            XCTAssertFalse(row.label.contains("Зарплата"), "An income is not a charge")
        }
        let total = app.descendants(matching: .any)["upcoming-charges-total"].firstMatch
        XCTAssertTrue(total.label.contains("До конца месяца"))
        reach(block, in: app)
        keep(app, "1-upcoming")

        let internet = rows.element(boundBy: 1)
        reach(internet, in: app)
        internet.tap()
        let note = app.textFields["recurring-note"]
        XCTAssertTrue(note.waitForExistence(timeout: 5))
        XCTAssertEqual(note.value as? String, "Интернет")
        XCTAssertTrue(app.buttons["save-recurring-payment"].exists)
        app.buttons["Отмена"].tap()

        let all = app.buttons["open-all-recurring"]
        reach(all, in: app)
        all.tap()
        XCTAssertTrue(app.buttons["add-recurring-payment"].waitForExistence(timeout: 5))
        XCTAssertEqual(app.buttons.matching(identifier: "edit-recurring-payment").count, 5)
        keep(app, "2-all-recurring")
        let cloud = app.buttons.matching(identifier: "edit-recurring-payment")
            .matching(NSPredicate(format: "label CONTAINS %@", "Облако")).firstMatch
        reach(cloud, in: app)
        cloud.tap()
        XCTAssertTrue(note.waitForExistence(timeout: 5))
        XCTAssertEqual(note.value as? String, "Облако")
        keep(app, "2-recurring-initial-preview")
        app.buttons["Отмена"].tap()
        XCTAssertTrue(note.waitForNonExistence(timeout: 5))
        app.buttons["close-recurring-payments"].tap()
        XCTAssertTrue(block.waitForExistence(timeout: 5))

        // Another month has no «ближайших» charges.
        app.buttons["expense-period-previous"].tap()
        XCTAssertFalse(app.descendants(matching: .any)["upcoming-charges"].exists)
    }

    func testEveryDesign() {
        for (design, theme) in [("confident", "original"), ("calmBank", "coast"), ("calmBank", "midnight")] {
            let app = launch(["-ryadom-ui-recurring", "-ryadom.design", design, "-ryadom.theme", theme])
            let first = app.buttons.matching(identifier: "upcoming-charge").firstMatch
            XCTAssertTrue(first.waitForExistence(timeout: 5), design)
            reach(first, in: app)
            keep(app, "3-design-\(design)-\(theme)")
            app.terminate()
        }
    }

    func testLargestTextInTheDarkTheme() {
        let app = launch(["-ryadom-ui-recurring", "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL",
                          "-ryadom.theme", "midnight"])
        let rows = app.buttons.matching(identifier: "upcoming-charge")
        XCTAssertTrue(rows.firstMatch.waitForExistence(timeout: 5))
        reach(rows.firstMatch, in: app)
        keep(app, "4-large-1")
        for index in 2...4 {
            app.swipeUp()
            keep(app, "4-large-\(index)")
        }
        let total = app.descendants(matching: .any)["upcoming-charges-total"].firstMatch
        reach(total, in: app, up: false)
        XCTAssertTrue(total.label.contains("EUR"), "Each currency is summed on its own")
        let all = app.buttons["open-all-recurring"]
        reach(all, in: app, up: false)
        all.tap()
        let cloud = app.buttons.matching(identifier: "edit-recurring-payment")
            .matching(NSPredicate(format: "label CONTAINS %@", "Облако")).firstMatch
        // Wait for the sheet to settle: a drag during its slide does not scroll the list. A tap that lands while the
        // page is still coming to rest after the drags above only stops it: tap once more then.
        let add = app.buttons["add-recurring-payment"]
        if !add.waitForExistence(timeout: 3), all.isHittable { all.tap() }
        add.shows(within: UIWait.step, "«Все» opens «Регулярные платежи»")
        _ = cloud.waitForExistence(timeout: 5)
        reach(cloud, in: app)
        keep(app, "4-large-list")
        cloud.tap()
        let note = app.textFields["recurring-note"]
        reach(note, in: app)
        XCTAssertEqual(note.value as? String, "Облако")
        keep(app, "4-large-preview")
    }

    // MARK: Helpers

    /// Scrolls towards the element until it can be tapped, with short drags that do not jump over it.
    /// At the largest text one payment is taller than the screen, so the list needs many drags.
    private func reach(_ element: XCUIElement, in app: XCUIApplication, up: Bool = true) {
        var drags = 0
        while !element.isHittable && drags < 30 {
            let window = app.windows.firstMatch
            let below = element.exists ? element.frame.midY > window.frame.midY : up
            let top = window.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.25))
            let middle = window.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.55))
            if below {
                middle.press(forDuration: 0.05, thenDragTo: top, withVelocity: .slow, thenHoldForDuration: 0.3)
            } else {
                top.press(forDuration: 0.05, thenDragTo: middle, withVelocity: .slow, thenHoldForDuration: 0.3)
            }
            drags += 1
        }
        XCTAssertTrue(element.isHittable, "\(element) is reachable")
    }

    private func keep(_ app: XCUIApplication, _ name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
