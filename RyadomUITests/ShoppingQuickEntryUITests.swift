import XCTest

final class ShoppingQuickEntryUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    func testAddingSeveralPurchasesAndChoosingASuggestion() {
        let app = XCUIApplication()
        app.launchArguments = ["-ryadom-ui-testing", "-ryadom-ui-sample", "-AppleLanguages", "(ru)"]
        app.launch()
        app.tabBars.buttons.element(boundBy: 3).tap()
        let input = app.textFields["shopping-input"]
        reveal(input, in: app)
        input.tap()
        input.typeText("Rice x2, Beans 500 g, Salt\n")
        let cancel = app.buttons["shopping-cancel-item"]
        reveal(cancel, in: app)
        cancel.tap()
        let rice = app.buttons["shopping-Rice"]
        reveal(rice, in: app)
        XCTAssertTrue(rice.label.contains("x2"), rice.label)
        let beans = app.buttons["shopping-Beans"]
        reveal(beans, in: app)
        XCTAssertTrue(beans.label.contains("500 g"))
        reveal(app.buttons["shopping-Salt"], in: app)
        reveal(input, in: app)
        input.tap()
        input.typeText(" RICE \n")
        reveal(app.staticTexts["shopping-duplicate"], in: app)
        reveal(cancel, in: app)
        cancel.tap()
        reveal(rice, in: app)
        rice.tap()
        reveal(input, in: app)
        input.tap()
        input.typeText("Ri")
        let suggestion = app.buttons["shopping-suggestion-Rice"]
        reveal(suggestion, in: app)
        suggestion.tap()
        reveal(cancel, in: app)
        cancel.tap()
        reveal(rice, in: app)
        XCTAssertEqual(rice.value as? String, "Не отмечено")
        XCTAssertTrue(rice.label.contains("x2"), rice.label)
        XCTAssertEqual(app.buttons.matching(identifier: "shopping-Rice").count, 1)
    }

    private func reveal(_ element: XCUIElement, in app: XCUIApplication) {
        let window = app.windows.firstMatch
        let top = window.coordinate(withNormalizedOffset: CGVector(dx: 0.53, dy: 0.30))
        let middle = window.coordinate(withNormalizedOffset: CGVector(dx: 0.53, dy: 0.49))
        for _ in 0..<12 where !element.isHittable {
            let above = element.exists && element.frame.midY < top.screenPoint.y
            let from = above ? top : middle
            let to = above ? middle : top
            from.press(forDuration: 0.05, thenDragTo: to, withVelocity: .slow, thenHoldForDuration: 0.3)
        }
        XCTAssertTrue(element.isHittable, "Could not reach \(element.identifier)")
    }
}
