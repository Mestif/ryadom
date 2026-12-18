import XCTest

final class OperationLocaleUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    func testEnglishFormsUseBritishDates() {
        checkForms(language: "en", region: "GB", separator: ".",
                   cancel: "Cancel", transfer: "Transfer")
    }

    func testSpanishFormsUseSpanishDatesAndDecimalComma() {
        checkForms(language: "es", region: "ES", separator: ",",
                   cancel: "Cancelar", transfer: "Transferencia")
    }

    private func checkForms(language: String, region: String, separator: String,
                            cancel: String, transfer: String) {
        let locale = Locale(identifier: "\(language)_\(region)")
        let date = Date.now.formatted(.dateTime.day().month(.abbreviated).year().locale(locale))
        let placeholder = "0\(separator)00"
        let app = XCUIApplication()
        app.launchArguments = ["-ryadom-ui-testing", "-ryadom-ui-income", "-ryadom-ui-account-balances",
                               "-ryadom-ui-reset-card", "-AppleLanguages", "(\(language))",
                               "-AppleLocale", locale.identifier]
        app.launch()

        let amount = app.textFields["entry-amount"]
        let operationDate = app.datePickers["entry-date"]
        let expense = app.buttons["quick-expense"].firstMatch
        XCTAssertTrue(expense.waitForExistence(timeout: 5))
        expense.tap()
        assertPlaceholder(placeholder, in: amount)
        amount.tap()
        amount.typeText("12")
        let decimalKey = app.keyboards.keys[separator]
        XCTAssertTrue(decimalKey.waitForExistence(timeout: 5))
        decimalKey.tap()
        amount.typeText("34")
        XCTAssertEqual(amount.value as? String, "12\(separator)34")
        let category = app.buttons["category-home"]
        reveal(category, in: app)
        category.tap()
        XCTAssertTrue(app.buttons["save-entry"].isEnabled)
        reveal(operationDate, in: app)
        assertDate(date, in: operationDate)
        app.buttons[cancel].tap()

        app.buttons["quick-income"].firstMatch.tap()
        assertPlaceholder(placeholder, in: amount)
        reveal(operationDate, in: app)
        assertDate(date, in: operationDate)
        app.buttons[cancel].tap()

        expense.tap()
        let transferOption = app.buttons[transfer]
        XCTAssertTrue(transferOption.waitForExistence(timeout: 5))
        transferOption.tap()
        assertPlaceholder(placeholder, in: amount)
        assertPlaceholder(placeholder, in: app.textFields["transfer-received"])
        reveal(operationDate, in: app)
        assertDate(date, in: operationDate)
        app.buttons[cancel].tap()

        app.buttons["open-settings"].tap()
        let recurring = app.buttons["open-recurring-payments"]
        reveal(recurring, in: app)
        recurring.tap()
        app.buttons["add-recurring-payment"].tap()
        assertPlaceholder(placeholder, in: app.textFields["recurring-amount"])
        let start = app.datePickers["recurring-start"]
        reveal(start, in: app)
        assertDate(date, in: start)
        let ends = app.switches["recurring-has-end"]
        reveal(ends, in: app)
        let control = ends.switches.firstMatch
        (control.exists ? control : ends).tap()
        XCTAssertEqual(ends.value as? String, "1")
        let lastDay = app.datePickers["recurring-end"]
        reveal(lastDay, in: app)
        assertDate(date, in: lastDay)
    }

    private func assertPlaceholder(_ expected: String, in field: XCUIElement,
                                   file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertTrue(field.waitForExistence(timeout: 5), file: file, line: line)
        XCTAssertEqual(field.placeholderValue, expected, file: file, line: line)
    }

    private func assertDate(_ expected: String, in picker: XCUIElement,
                            file: StaticString = #filePath, line: UInt = #line) {
        let description = picker.debugDescription
        XCTAssertTrue(description.contains(expected), description, file: file, line: line)
    }

    private func reveal(_ element: XCUIElement, in app: XCUIApplication,
                        file: StaticString = #filePath, line: UInt = #line) {
        for _ in 0..<6 where !element.isHittable { app.swipeUp() }
        XCTAssertTrue(element.isHittable, "\(element)", file: file, line: line)
    }
}
