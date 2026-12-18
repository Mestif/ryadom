import XCTest

/// Puts a list on the Lock Screen from its «•••» menu and takes it off with the badge, keeping screenshots.
final class LockScreenListUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    func testListMenuShowsAndBadgeHides() {
        let app = XCUIApplication()
        app.launchArguments = ["-ryadom-ui-testing", "-ryadom-ui-sample"]
        app.launch()
        app.tabBars.buttons["Списки"].tap()

        let actions = app.buttons["shopping-list-actions"]
        XCTAssertTrue(actions.waitForExistence(timeout: 5))
        actions.tap()
        let show = app.buttons["Показать на экране блокировки"]
        XCTAssertTrue(show.waitForExistence(timeout: 5))
        keep(app, "1-menu")
        show.tap()

        let badge = app.buttons["shopping-lock-screen-badge"]
        XCTAssertTrue(badge.waitForExistence(timeout: 10))
        keep(app, "2-badge")

        actions.tap()
        XCTAssertTrue(app.buttons["Убрать с экрана блокировки"].waitForExistence(timeout: 5))
        keep(app, "3-menu-shown")
        app.buttons["Убрать с экрана блокировки"].tap()
        let gone = NSPredicate(format: "exists == false")
        expectation(for: gone, evaluatedWith: badge)
        waitForExpectations(timeout: 10)

        // The badge alone also takes the list off.
        actions.tap()
        app.buttons["Показать на экране блокировки"].tap()
        XCTAssertTrue(badge.waitForExistence(timeout: 10))
        badge.tap()
        expectation(for: gone, evaluatedWith: badge)
        waitForExpectations(timeout: 10)
    }

    private func keep(_ app: XCUIApplication, _ name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
