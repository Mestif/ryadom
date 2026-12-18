import XCTest

/// Walks through renaming a category and changing its icon, keeping screenshots for review.
final class CategoryEditingUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    func testEditCategoryFromSettingsAndExpenseForm() {
        let app = XCUIApplication()
        app.launchArguments = ["-ryadom-ui-testing"]
        app.launch()

        app.buttons["open-settings"].tap()
        let categoriesLink = app.buttons["open-categories"]
        XCTAssertTrue(categoriesLink.waitForExistence(timeout: 5))
        var swipes = 0
        while !categoriesLink.isHittable && swipes < 10 {
            app.swipeUp()
            swipes += 1
        }
        categoriesLink.tap()
        let groceries = app.buttons["edit-category-groceries"]
        XCTAssertTrue(groceries.waitForExistence(timeout: 5))
        keep(app, "1-categories")

        groceries.tap()
        let name = app.textFields["category-name"]
        XCTAssertTrue(name.waitForExistence(timeout: 5))
        name.coordinate(withNormalizedOffset: CGVector(dx: 0.97, dy: 0.5)).tap()
        let current = name.value as? String ?? ""
        name.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: current.count) + "Еда\n")
        app.buttons["category-color-home"].tap()
        XCTAssertTrue(app.buttons["category-color-home"].isSelected)
        app.buttons["category-icon-cart"].tap()
        keep(app, "2-editor")
        app.buttons["save-category"].tap()
        XCTAssertTrue(app.staticTexts["Еда"].waitForExistence(timeout: 5))
        keep(app, "3-renamed")

        app.navigationBars.buttons.element(boundBy: 0).tap()
        app.buttons["close-settings"].tap()
        app.buttons["quick-expense"].firstMatch.tap()
        let tile = app.buttons["category-groceries"]
        XCTAssertTrue(tile.waitForExistence(timeout: 5))
        XCTAssertTrue(tile.label.contains("Еда"))
        tile.press(forDuration: 1.0)
        XCTAssertTrue(app.buttons["Изменить категорию"].waitForExistence(timeout: 5))
        keep(app, "4-context-menu")
        app.buttons["Изменить категорию"].tap()
        XCTAssertTrue(app.textFields["category-name"].waitForExistence(timeout: 5))
        keep(app, "5-editor-from-expense")
    }

    func testBuiltInCategoryCanBeHiddenAndRestored() {
        let app = XCUIApplication()
        app.launchArguments = ["-ryadom-ui-testing", "-ryadom-ui-starter-categories", "-AppleLanguages", "(ru)"]
        app.launch()

        func openCategories() {
            app.buttons["open-settings"].tap()
            let link = app.buttons["open-categories"]
            for _ in 0..<8 where !link.isHittable { app.swipeUp() }
            XCTAssertTrue(link.isHittable)
            link.tap()
        }

        func openExpense() {
            app.navigationBars.buttons.firstMatch.tap()
            app.buttons["close-settings"].tap()
            app.buttons["quick-expense"].firstMatch.tap()
            XCTAssertTrue(app.buttons["category-groceries"].waitForExistence(timeout: 5))
        }

        openCategories()
        let visibility = app.buttons["visibility-category-dining"]
        XCTAssertTrue(visibility.waitForExistence(timeout: 5))
        XCTAssertEqual(visibility.label, "Скрыть категорию")
        visibility.tap()
        XCTAssertEqual(visibility.label, "Показать категорию")
        XCTAssertTrue(app.buttons["edit-category-dining"].exists)
        keep(app, "hidden-category")

        openExpense()
        XCTAssertFalse(app.buttons["category-dining"].exists)
        app.buttons["Отмена"].tap()

        openCategories()
        visibility.tap()
        XCTAssertEqual(visibility.label, "Скрыть категорию")
        openExpense()
        XCTAssertTrue(app.buttons["category-dining"].waitForExistence(timeout: 5))
    }

    func testMostUsedCategoryIsTheFirstTileInTheNextNewExpense() {
        let app = XCUIApplication()
        app.launchArguments = ["-ryadom-ui-testing", "-AppleLanguages", "(ru)",
                               "-ryadom.entryCategoriesByFrequency", "YES"]
        app.launch()

        let open = app.buttons["quick-expense"].firstMatch
        let amount = app.textFields["entry-amount"]
        let tiles = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "category-"))
        open.tap()
        XCTAssertTrue(amount.waitForExistence(timeout: 5))
        XCTAssertTrue(tiles.firstMatch.waitForExistence(timeout: 5))
        XCTAssertEqual(tiles.firstMatch.identifier, "category-groceries")
        amount.tap()
        amount.typeText("12")
        app.buttons["category-home"].tap()
        XCTAssertEqual(tiles.firstMatch.identifier, "category-groceries")
        app.buttons["add-entry"].tap()
        XCTAssertTrue(amount.waitForNonExistence(timeout: 5))

        open.tap()
        XCTAssertTrue(amount.waitForExistence(timeout: 5))
        let home = app.buttons["category-home"]
        XCTAssertTrue(home.waitForExistence(timeout: 5))
        XCTAssertEqual(tiles.firstMatch.identifier, "category-home")
        XCTAssertLessThan(home.frame.minX, app.buttons["category-groceries"].frame.minX)
        XCTAssertFalse(home.isSelected)
    }

    private func keep(_ app: XCUIApplication, _ name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
