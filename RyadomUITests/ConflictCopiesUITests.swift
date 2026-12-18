import XCTest

/// Shows the copies left in iCloud and asks before deleting them, keeping screenshots for review.
final class ConflictCopiesUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    func testLeftCopiesAreShownAndDeletionAsksFirst() {
        let app = XCUIApplication()
        app.launchArguments = ["-ryadom-ui-testing", "-ryadom-ui-conflicts"]
        app.launch()
        app.buttons["open-settings"].tap()
        XCTAssertTrue(app.staticTexts["Не удалось объединить копий: 2"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["save-conflict-copies"].exists)
        keep(app, "1-copies")

        app.buttons["discard-conflict-copies"].tap()
        XCTAssertTrue(app.buttons["confirm-discard-conflict-copies"].waitForExistence(timeout: 5))
        keep(app, "2-confirm")
        // On iOS 26 the question is a popover without a cancel button: tapping outside closes it.
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.97)).tap()
        XCTAssertTrue(app.buttons["confirm-discard-conflict-copies"].waitForNonExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["Не удалось объединить копий: 2"].waitForExistence(timeout: 5))
    }

    private func keep(_ app: XCUIApplication, _ name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
