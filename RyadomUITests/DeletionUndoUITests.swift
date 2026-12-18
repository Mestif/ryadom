import XCTest

/// «Удалено: … · Отменить» after deleting an item, a list, a note or a reminder: the banner sits above
/// the tab bar, «Отменить» brings the record back in its place, and the banner goes by itself.
final class DeletionUndoUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    private func launch() -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-ryadom-ui-testing", "-ryadom-ui-sample"]
        app.launch()
        return app
    }

    func testDeletingCheckedItemsOffersOneUndoForTheWholeGroup() {
        let app = launch()
        app.tabBars.buttons.element(boundBy: 3).tap()
        let milk = app.buttons["shopping-Молоко"]
        XCTAssertTrue(milk.waitForExistence(timeout: 5))
        milk.tap()
        let checked = app.buttons["shopping-checked"]
        checked.tap()
        let remove = app.buttons["delete-checked-items"]
        XCTAssertTrue(remove.waitForExistence(timeout: 5))
        if !remove.isHittable { app.swipeUp() }
        remove.tap()
        let undo = app.buttons["undo-deletion"]
        XCTAssertTrue(undo.waitForExistence(timeout: 3))
        XCTAssertFalse(checked.exists)
        undo.tap()
        XCTAssertTrue(checked.waitForExistence(timeout: 5))
        XCTAssertTrue(milk.waitForExistence(timeout: 5))
        XCTAssertEqual(milk.value as? String, "Отмечено")
        XCTAssertEqual(app.buttons["shopping-Чай"].value as? String, "Отмечено")
        XCTAssertEqual(app.buttons["shopping-Яблоки"].value as? String, "Не отмечено")
    }

    func testItemComesBackInItsPlaceAndBannerGoesBySelf() {
        let app = launch()
        app.tabBars.buttons.element(boundBy: 3).tap()
        let apples = app.buttons["shopping-Яблоки"]
        XCTAssertTrue(apples.waitForExistence(timeout: 5))

        apples.swipeLeft()
        app.buttons["Удалить"].firstMatch.tap()
        let undo = app.buttons["undo-deletion"]
        XCTAssertTrue(undo.waitForExistence(timeout: 3))
        XCTAssertFalse(apples.exists)
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "Яблоки")).firstMatch.exists)
        let tabBar = app.tabBars.firstMatch
        if tabBar.exists {
            XCTAssertLessThanOrEqual(undo.frame.maxY, tabBar.frame.minY + 1, "The banner does not cover the tab bar")
        }
        keep(app, "1-item-banner")

        undo.tap()
        XCTAssertTrue(apples.waitForExistence(timeout: 3))
        XCTAssertFalse(undo.exists)
        let milk = app.buttons["shopping-Молоко"], bread = app.buttons["shopping-Хлеб"]
        XCTAssertLessThan(milk.frame.midY, apples.frame.midY)
        XCTAssertLessThan(apples.frame.midY, bread.frame.midY)
        keep(app, "2-item-back")

        apples.swipeLeft()
        app.buttons["Удалить"].firstMatch.tap()
        XCTAssertTrue(undo.waitForExistence(timeout: 3))
        XCTAssertTrue(waitForDisappearance(undo, timeout: 8), "The banner goes by itself")
        XCTAssertFalse(apples.exists)
    }

    /// The banner is short-lived: about three seconds, a swipe down or a tap hides it at once,
    /// and the next deletion replaces it.
    func testBannerIsShortAndCanBeSwipedAway() {
        let app = launch()
        app.tabBars.buttons.element(boundBy: 3).tap()
        let undo = app.buttons["undo-deletion"]
        func delete(_ name: String) {
            let item = app.buttons["shopping-\(name)"]
            XCTAssertTrue(item.waitForExistence(timeout: 5), name)
            item.swipeLeft()
            app.buttons["Удалить"].firstMatch.tap()
            XCTAssertTrue(undo.waitForExistence(timeout: 3), name)
        }

        delete("Яблоки")
        app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "Яблоки")).firstMatch.swipeDown()
        XCTAssertTrue(waitForDisappearance(undo, timeout: 2), "A swipe down hides the banner")

        delete("Молоко")
        delete("Хлеб")
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "Хлеб")).firstMatch.exists,
                      "The new banner replaces the old one")
        XCTAssertFalse(app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "Молоко")).firstMatch.exists)
        let start = Date()
        XCTAssertTrue(waitForDisappearance(undo, timeout: 6))
        XCTAssertLessThan(Date().timeIntervalSince(start), 4.5, "Gone in about three seconds")
    }

    func testListComesBackWithItsItems() {
        let app = launch()
        app.tabBars.buttons.element(boundBy: 3).tap()
        let actions = app.buttons["shopping-list-actions"]
        XCTAssertTrue(actions.waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["shopping-Молоко"].exists)

        actions.tap()
        app.buttons["Удалить список"].tap()
        let confirm = app.alerts.buttons["Удалить"]
        XCTAssertTrue(confirm.waitForExistence(timeout: 3))
        confirm.tap()
        let undo = app.buttons["undo-deletion"]
        XCTAssertTrue(undo.waitForExistence(timeout: 3))
        XCTAssertFalse(app.buttons["shopping-Молоко"].exists)
        keep(app, "3-list-banner")

        undo.tap()
        XCTAssertTrue(app.buttons["shopping-Молоко"].waitForExistence(timeout: 3))
        XCTAssertTrue(app.buttons["shopping-Яблоки"].exists)
        keep(app, "4-list-back")
    }

    func testNoteComesBack() {
        let app = launch()
        app.tabBars.buttons.element(boundBy: 3).tap()
        let newNote = app.buttons["new-note"]
        XCTAssertTrue(newNote.waitForExistence(timeout: 5))
        reach(newNote, in: app)
        newNote.tap()
        let text = app.textViews["list-note"]
        XCTAssertTrue(text.waitForExistence(timeout: 5))
        text.typeText("Код домофона 25")
        app.buttons["save-note"].tap()

        let row = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "Код домофона")).firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 5))
        reach(row, in: app)
        row.tap()
        app.buttons["delete-note"].tap()
        let confirm = app.alerts.buttons["Удалить"]
        XCTAssertTrue(confirm.waitForExistence(timeout: 3))
        confirm.tap()
        let undo = app.buttons["undo-deletion"]
        XCTAssertTrue(undo.waitForExistence(timeout: 3))
        XCTAssertFalse(row.exists)
        keep(app, "5-note-banner")

        undo.tap()
        XCTAssertTrue(row.waitForExistence(timeout: 3))
    }

    func testReminderComesBack() {
        let app = launch()
        app.tabBars.buttons.element(boundBy: 2).tap()
        let event = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Приём у врача")).firstMatch
        XCTAssertTrue(event.waitForExistence(timeout: 5))
        // The swipe «Удалить», as in a list (the form's «Удалить напоминание» is behind the card's «Редактировать»).
        event.scrolledIntoView(in: app)
        event.swipeLeft()
        let delete = app.buttons["Удалить"].firstMatch
        XCTAssertTrue(delete.waitForExistence(timeout: 5))
        delete.tap()

        let undo = app.buttons["undo-deletion"]
        XCTAssertTrue(undo.waitForExistence(timeout: 5))
        XCTAssertFalse(event.exists)
        keep(app, "6-reminder-banner")

        undo.tap()
        XCTAssertTrue(event.waitForExistence(timeout: 3))
        keep(app, "7-reminder-back")
    }

    func testOperationComesBack() {
        let app = launch()
        app.tabBars.buttons.element(boundBy: 1).tap()
        let row = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "Продукты на неделю")).firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 5))
        reach(row, in: app)
        row.tap()
        // The short operation card deletes at once: «Отменить» is the way back.
        let delete = app.buttons["operation-card-delete"]
        XCTAssertTrue(delete.waitForExistence(timeout: 5))
        delete.tap()

        let undo = app.buttons["undo-deletion"]
        XCTAssertTrue(undo.waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "72,50")).firstMatch.exists,
                      "The banner names the amount")
        XCTAssertFalse(row.exists)
        keep(app, "9-operation-banner")

        undo.tap()
        XCTAssertTrue(row.waitForExistence(timeout: 3))
    }

    func testBannerAtLargestTextAndInTheDarkTheme() {
        let app = XCUIApplication()
        app.launchArguments = ["-ryadom-ui-testing", "-ryadom-ui-sample",
                               "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL",
                               "-ryadom.theme", "midnight"]
        app.launch()
        app.tabBars.buttons.element(boundBy: 3).tap()
        let milk = app.buttons["shopping-Молоко"]
        XCTAssertTrue(milk.waitForExistence(timeout: 5))
        reach(milk, in: app)
        milk.swipeLeft()
        app.buttons["Удалить"].firstMatch.tap()
        let undo = app.buttons["undo-deletion"]
        XCTAssertTrue(undo.waitForExistence(timeout: 3))
        XCTAssertTrue(undo.isHittable)
        // The banner lives three seconds: «Отменить» first, the picture on the second deletion.
        undo.tap()
        XCTAssertTrue(milk.waitForExistence(timeout: 3))
        milk.swipeLeft()
        app.buttons["Удалить"].firstMatch.tap()
        XCTAssertTrue(undo.waitForExistence(timeout: 3))
        keep(app, "8-large-text-banner")
    }

    // MARK: Helpers

    private func reach(_ element: XCUIElement, in app: XCUIApplication) {
        var swipes = 0
        while !element.isHittable && swipes < 8 {
            app.swipeUp()
            swipes += 1
        }
        if swipes > 0 { sleep(1) }
    }

    private func waitForDisappearance(_ element: XCUIElement, timeout: TimeInterval) -> Bool {
        let gone = expectation(for: NSPredicate(format: "exists == false"), evaluatedWith: element)
        return XCTWaiter().wait(for: [gone], timeout: timeout) == .completed
    }

    private func keep(_ app: XCUIApplication, _ name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
