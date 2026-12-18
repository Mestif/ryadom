import XCTest

/// «Скрывать суммы» sits in Settings → «Защита», starts off, works without the Face ID lock and turns off again.
final class AmountPrivacyUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    func testHideAmountsCanBeTurnedOnAndOff() {
        let app = XCUIApplication()
        app.launchArguments = ["-ryadom-ui-testing", "-ryadom-ui-sample"]
        app.launch()

        app.buttons["open-settings"].tap()
        let toggle = app.switches["hide-amounts-toggle"]
        XCTAssertTrue(toggle.waitForExistence(timeout: 5))
        let settings = app.scrollViews.firstMatch
        // A visible edge of the row is hittable even when the switch itself is below the screen.
        func switchIsVisible() -> Bool {
            toggle.isHittable && toggle.frame.maxY <= settings.frame.maxY
        }
        var swipes = 0
        while !switchIsVisible() && swipes < 8 {
            settings.swipeUp()
            swipes += 1
        }
        XCTAssertTrue(switchIsVisible())
        if isOn(toggle) { flip(toggle) }
        XCTAssertFalse(isOn(toggle), "The option starts off")
        XCTAssertFalse(app.buttons["app-lock-delay"].exists, "The Face ID lock stays off")

        flip(toggle)
        XCTAssertTrue(isOn(toggle))
        XCTAssertFalse(app.buttons["app-lock-delay"].exists, "Hiding amounts does not turn on the lock")
        keep(app, "1-on")

        flip(toggle)
        XCTAssertFalse(isOn(toggle))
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
