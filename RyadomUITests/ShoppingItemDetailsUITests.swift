import XCTest

final class ShoppingItemDetailsUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    func testLongPressShowsTheAuthorWithoutCheckingTheItem() {
        for largestText in [false, true] {
            let app = XCUIApplication()
            app.launchArguments = ["-ryadom-ui-testing", "-ryadom-ui-sample", "-ryadom-ui-completion",
                                   "-AppleLanguages", "(ru)", "-AppleLocale", "ru_BY"]
            if largestText {
                app.launchArguments += ["-ryadom.design", "calmBank", "-ryadom.theme", "midnight",
                                        "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]
            }
            app.launch()
            app.tabBars.buttons.element(boundBy: 3).tap()
            let input = app.textFields["shopping-input"]
            reveal(input, in: app)
            input.tap()
            input.typeText("Rice 500 g\n")
            let cancel = app.buttons["shopping-cancel-item"]
            if cancel.isHittable { cancel.tap() }

            let row = app.buttons["shopping-Rice"]
            reveal(row, in: app)
            XCTAssertTrue(row.label.contains("500 g"), row.label)
            XCTAssertFalse(row.label.contains("Аня"), row.label)
            row.press(forDuration: 1.1)
            let details = app.buttons["Подробности пункта"]
            XCTAssertTrue(details.waitForExistence(timeout: 5))
            keep(app, largestText ? "item-preview-ax5" : "item-preview")
            details.tap()
            let close = app.buttons["close-shopping-details"]
            XCTAssertTrue(close.waitForExistence(timeout: 5))
            let added = app.descendants(matching: .any)
                .matching(NSPredicate(format: "label BEGINSWITH %@ AND label CONTAINS %@", "Добавлено", "Аня · ")).firstMatch
            XCTAssertTrue(added.waitForExistence(timeout: 5))
            let quantity = app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@ AND label CONTAINS %@",
                                                                "Количество", "500 g")).firstMatch
            XCTAssertTrue(quantity.exists)
            keep(app, largestText ? "item-details-ax5" : "item-details")
            close.tap()
            XCTAssertTrue(close.waitForNonExistence(timeout: 5))
            XCTAssertEqual(row.value as? String, "Не отмечено")
            app.terminate()
        }
    }

    private func reveal(_ element: XCUIElement, in app: XCUIApplication) {
        let window = app.windows.firstMatch
        let top = window.coordinate(withNormalizedOffset: CGVector(dx: 0.53, dy: 0.33))
        let middle = window.coordinate(withNormalizedOffset: CGVector(dx: 0.53, dy: 0.58))
        for _ in 0..<12 where !element.isHittable {
            if element.exists && element.frame.midY < window.frame.midY {
                top.press(forDuration: 0.05, thenDragTo: middle, withVelocity: .slow, thenHoldForDuration: 0.3)
            } else {
                middle.press(forDuration: 0.05, thenDragTo: top, withVelocity: .slow, thenHoldForDuration: 0.3)
            }
        }
        XCTAssertTrue(element.isHittable)
    }

    private func keep(_ app: XCUIApplication, _ name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
