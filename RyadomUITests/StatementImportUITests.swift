import XCTest

/// Opens the import with a sample bank CSV, checks the guessed columns and adds the operations.
final class StatementImportUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    func testImportSampleStatement() {
        let app = XCUIApplication()
        app.launchArguments = ["-ryadom-ui-testing", "-ryadom-ui-statement"]
        app.launch()

        app.buttons["open-settings"].tap()
        let link = app.buttons["open-statement-import"]
        XCTAssertTrue(link.waitForExistence(timeout: 5))
        var swipes = 0
        while !link.isHittable && swipes < 10 {
            app.swipeUp()
            swipes += 1
        }
        keep(app, "1-settings")
        link.tap()

        let found = app.descendants(matching: .any)["statement-import-found"]
        XCTAssertTrue(app.buttons["statement-import-select"].waitForExistence(timeout: 5))
        keep(app, "2-columns")
        let commit = app.buttons["statement-import-commit"]
        swipes = 0
        while !commit.isHittable && swipes < 10 {
            app.swipeUp()
            swipes += 1
        }
        XCTAssertTrue(found.exists)
        XCTAssertTrue(commit.label.contains("6"), commit.label)
        keep(app, "3-check")
        commit.tap()
        XCTAssertTrue(app.descendants(matching: .any)["statement-import-success"].waitForExistence(timeout: 5))
        XCTAssertFalse(commit.isEnabled)
        keep(app, "4-added")
    }

    private func keep(_ app: XCUIApplication, _ name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
