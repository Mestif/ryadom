import XCTest

final class RecurringPaymentUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    func testCreateFromExpenseThenPauseDeleteAndUndoInSettings() {
        let app = XCUIApplication()
        app.launchArguments = ["-ryadom-ui-testing", "-AppleLanguages", "(ru)"]
        app.launch()

        app.buttons["quick-expense"].firstMatch.tap()
        let amount = app.textFields["entry-amount"]
        XCTAssertTrue(amount.waitForExistence(timeout: 5))
        amount.tap()
        amount.typeText("25")
        app.buttons["category-home"].tap()
        let makeRecurring = app.buttons["make-recurring"]
        reveal(makeRecurring, in: app)
        makeRecurring.tap()

        let draftAmount = app.textFields["recurring-amount"]
        XCTAssertTrue(draftAmount.waitForExistence(timeout: 5))
        XCTAssertEqual((draftAmount.value as? String)?.filter(\.isNumber), "2500")
        app.buttons["save-recurring-payment"].tap()
        let cancelExpense = app.buttons["Отмена"]
        XCTAssertTrue(cancelExpense.waitForExistence(timeout: 5))
        cancelExpense.tap()

        let settings = app.buttons["open-settings"]
        XCTAssertTrue(settings.waitForExistence(timeout: 5))
        settings.tap()
        let recurring = app.buttons["open-recurring-payments"]
        reveal(recurring, in: app)
        recurring.tap()

        let actions = app.buttons["recurring-payment-actions"]
        XCTAssertTrue(actions.waitForExistence(timeout: 5))
        actions.tap()
        app.buttons["Приостановить"].tap()
        XCTAssertTrue(app.staticTexts["На паузе"].exists ||
                      app.buttons["edit-recurring-payment"].label.contains("На паузе"))

        actions.tap()
        app.buttons["Удалить"].tap()
        let confirm = app.buttons["Удалить"].firstMatch
        XCTAssertTrue(confirm.waitForExistence(timeout: 5))
        confirm.tap()
        let undo = app.buttons["undo-deletion"]
        XCTAssertTrue(undo.waitForExistence(timeout: 4))
        undo.tap()
        XCTAssertTrue(actions.waitForExistence(timeout: 5))
    }

    private func reveal(_ element: XCUIElement, in app: XCUIApplication) {
        for _ in 0..<6 where !element.isHittable { app.swipeUp() }
        XCTAssertTrue(element.isHittable)
    }
}
