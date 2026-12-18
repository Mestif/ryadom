import XCTest

/// «Списки»: the list card with what is left, ticks, the «Отмечено» block and notes, in every design;
/// the «Магазин» icon is offered and suggested for a new list.
final class ListsDesignUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    func testListCardAndStoreIcon() {
        let app = XCUIApplication()
        app.launchArguments = ["-ryadom-ui-testing", "-ryadom-ui-sample"]
        app.launch()
        app.tabBars.buttons.element(boundBy: 3).tap()

        let progress = app.otherElements["shopping-progress"].firstMatch
        let anyProgress = progress.waitForExistence(timeout: 5) ? progress : app.staticTexts["shopping-progress"]
        XCTAssertTrue(anyProgress.exists, "The list card shows what is left")
        XCTAssertTrue(app.buttons["shopping-checked"].exists)
        keep(app, "1-list")

        app.buttons["shopping-checked"].tap()
        XCTAssertTrue(app.buttons["Снять все отметки"].waitForExistence(timeout: 5))
        keep(app, "2-checked-open")

        app.buttons["new-list"].firstMatch.tap()
        let store = app.buttons["list-icon-storefront"]
        XCTAssertTrue(store.waitForExistence(timeout: 5))
        XCTAssertTrue(store.isSelected, "A new list starts with the store icon")
        keep(app, "3-new-list")
    }

    /// At an accessibility text size the name and the buttons stack, and nothing of the card is lost.
    func testListCardAtLargeText() {
        let app = XCUIApplication()
        app.launchArguments = ["-ryadom-ui-testing", "-ryadom-ui-sample",
                               "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXL"]
        app.launch()
        app.tabBars.buttons.element(boundBy: 3).tap()

        XCTAssertTrue(app.buttons["select-shopping-list"].firstMatch.waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["new-list"].firstMatch.exists)
        keep(app, "4-large-text")

        let newNote = app.buttons["new-note"]
        var swipes = 0
        while !newNote.isHittable && swipes < 6 {
            app.swipeUp()
            swipes += 1
        }
        XCTAssertTrue(newNote.isHittable)
        keep(app, "5-large-notes")
    }

    private func keep(_ app: XCUIApplication, _ name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
