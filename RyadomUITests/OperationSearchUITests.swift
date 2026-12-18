import XCTest

final class OperationSearchUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    func testSearchAmountAndResetWithActiveCategory() {
        let app = XCUIApplication()
        app.launchArguments = ["-ryadom-ui-testing", "-ryadom-ui-sample", "-AppleLanguages", "(ru)"]
        app.launch()
        app.tabBars.buttons.element(boundBy: 1).tap()

        let category = app.buttons["operation-summary-transport"]
        let showCategories = app.buttons["toggle-expense-categories"]
        reveal(showCategories, in: app)
        showCategories.tap()
        reveal(category, in: app)
        category.tap()
        let field = app.textFields["operation-search"]
        reveal(field, in: app)
        field.tap()
        field.typeText("18.80\n")

        let taxi = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "Такси")).firstMatch
        XCTAssertTrue(taxi.waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "Аптека")).firstMatch.exists)

        app.buttons["clear-operation-search"].tap()
        field.tap()
        field.typeText("999999\n")
        XCTAssertTrue(app.staticTexts["Операции не найдены"].waitForExistence(timeout: 5))
        let reset = app.buttons["reset-operation-search"]
        reveal(reset, in: app)
        reset.tap()

        XCTAssertTrue(taxi.waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["operation-filters"].label.contains("Транспорт"))
        XCTAssertFalse(app.staticTexts["Операции не найдены"].exists)

        field.tap()
        field.typeText("18.80\n")
        for _ in 0..<6 where !showCategories.isHittable { app.swipeDown() }
        XCTAssertTrue(showCategories.isHittable)
        showCategories.tap()
        for _ in 0..<6 where !category.isHittable { app.swipeDown() }
        XCTAssertTrue(category.isHittable)
        XCTAssertTrue(category.isSelected)
        category.tap()
        reveal(field, in: app)
        XCTAssertEqual(field.value as? String, "18.80")
        XCTAssertTrue(taxi.waitForExistence(timeout: 5))
        XCTAssertEqual(app.buttons["operation-filters"].label, "Все")
    }

    private func reveal(_ element: XCUIElement, in app: XCUIApplication) {
        for _ in 0..<6 where !element.isHittable { app.swipeUp() }
        XCTAssertTrue(element.isHittable)
    }
}
