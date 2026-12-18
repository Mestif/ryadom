import XCTest

/// Opens the Apple Pay page before and after the first Wallet payment, keeping screenshots for review.
final class ApplePaySetupUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    func testSetupStepsThenConnectedStatus() {
        let app = XCUIApplication()
        app.launchArguments = ["-ryadom-ui-testing", "-lastWalletPaymentAt", "0",
                              "-lastWalletFailure", "Сумма: «», продавец: «», валюта: «»", "-lastWalletFailureAt", "1796100000"]
        app.launch()
        openPage(app)
        XCTAssertTrue(app.staticTexts["Ещё не сработало"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["Последний запуск не удался"].exists)
        XCTAssertTrue(app.buttons["open-shortcuts"].exists)
        keep(app, "1-not-connected")
        app.terminate()

        app.launchArguments = ["-ryadom-ui-testing", "-ryadom-ui-sample", "-lastWalletPaymentAt", "1796100000", "-lastWalletFailure", ""]
        app.launch()
        openPage(app)
        XCTAssertTrue(app.staticTexts["Подключено"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["Как настроить ещё раз"].exists)
        XCTAssertFalse(app.staticTexts["Последний запуск не удался"].exists)
        keep(app, "2-connected")
    }

    private func openPage(_ app: XCUIApplication) {
        app.buttons["open-settings"].tap()
        let link = app.buttons["open-apple-pay-setup"]
        XCTAssertTrue(link.waitForExistence(timeout: 5))
        var swipes = 0
        while !link.isHittable && swipes < 8 {
            app.swipeUp()
            swipes += 1
        }
        link.tap()
    }

    private func keep(_ app: XCUIApplication, _ name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
