import XCTest

/// «Вход по Face ID»: off by default, turned on in Settings, covers the app after the background and at launch,
/// and turns off again. `-ryadom-ui-app-lock` lets the lock work in UI tests, where unlocking always passes.
final class AppLockUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    func testLockCanBeTurnedOnAndOff() {
        let app = XCUIApplication()
        app.launchArguments = ["-ryadom-ui-testing", "-ryadom-ui-sample", "-ryadom-ui-app-lock"]
        app.launch()
        let unlock = app.buttons["app-unlock"]
        if unlock.waitForExistence(timeout: 2) { unlock.tap() }

        let toggle = openLockSettings(app)
        if isOn(toggle) { flip(toggle) }
        XCTAssertFalse(isOn(toggle), "The option starts off")
        XCTAssertFalse(app.buttons["app-lock-delay"].exists)

        flip(toggle)
        XCTAssertTrue(app.buttons["app-lock-delay"].waitForExistence(timeout: 5))
        XCTAssertTrue(isOn(toggle))
        app.buttons["app-lock-delay"].tap()
        let immediately = app.buttons["Сразу"]
        XCTAssertTrue(immediately.waitForExistence(timeout: 5))
        immediately.tap()
        keep(app, "1-settings")
        app.buttons["close-settings"].tap()

        // Back from the background: the cover hides the app until it is unlocked.
        XCUIDevice.shared.press(.home)
        app.activate()
        XCTAssertTrue(unlock.waitForExistence(timeout: 5))
        keep(app, "2-locked")
        unlock.tap()
        XCTAssertTrue(app.buttons["quick-expense"].firstMatch.waitForExistence(timeout: 5))
        XCTAssertFalse(unlock.exists)

        // At launch.
        app.terminate()
        app.launch()
        XCTAssertTrue(unlock.waitForExistence(timeout: 5))
        unlock.tap()

        let again = openLockSettings(app)
        flip(again)
        XCTAssertFalse(isOn(again))
        XCTAssertFalse(app.buttons["app-lock-delay"].waitForExistence(timeout: 1))
        app.buttons["close-settings"].tap()

        app.terminate()
        app.launch()
        XCTAssertTrue(app.buttons["quick-expense"].firstMatch.waitForExistence(timeout: 5))
        XCTAssertFalse(unlock.exists, "Off again: no lock at launch")
    }

    private func openLockSettings(_ app: XCUIApplication) -> XCUIElement {
        app.buttons["open-settings"].tap()
        let toggle = app.switches["app-lock-toggle"]
        XCTAssertTrue(toggle.waitForExistence(timeout: 5))
        var swipes = 0
        while !toggle.isHittable && swipes < 8 {
            app.swipeUp()
            swipes += 1
        }
        return toggle
    }

    private func isOn(_ toggle: XCUIElement) -> Bool {
        (toggle.value as? String) == "1"
    }

    private func flip(_ toggle: XCUIElement) {
        let before = isOn(toggle)
        toggle.coordinate(withNormalizedOffset: CGVector(dx: 0.92, dy: 0.5)).tap()
        let flipped = NSPredicate { _, _ in self.isOn(toggle) != before }
        wait(for: [XCTNSPredicateExpectation(predicate: flipped, object: nil)], timeout: 5)
    }

    private func keep(_ app: XCUIApplication, _ name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
