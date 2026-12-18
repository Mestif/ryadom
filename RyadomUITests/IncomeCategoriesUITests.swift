import XCTest

/// The family's own income categories: made from the income form, shown in «Доходы» on «Финансы», edited and
/// deleted in «Категории → Доходы», a built-in one hidden from the form. Screenshots are kept for review.
final class IncomeCategoriesUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    private func launch(_ extra: [String] = []) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-ryadom-ui-testing", "-ryadom-ui-sample", "-AppleLanguages", "(ru)", "-AppleLocale", "ru_BY"] + extra
        app.launch()
        return app
    }

    func testOwnIncomeCategoryFromTheFormToFinanceAndDeletion() {
        let app = launch(["-ryadom-ui-income"])
        app.tabBars.buttons.element(boundBy: 1).tap()
        let add = app.buttons["add-finance-income"]
        reveal(add, in: app)
        add.tap()

        let amount = app.textFields["entry-amount"]
        XCTAssertTrue(amount.waitForExistence(timeout: 5))
        let tiles = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "category-"))
        XCTAssertTrue(tiles.firstMatch.waitForExistence(timeout: 5))
        XCTAssertEqual(tiles.matching(NSPredicate(format: "selected == true")).count, 0, "Nothing is chosen in advance")
        XCTAssertEqual(tiles.element(boundBy: tiles.count - 1).identifier, "category-income-other", "«Прочие доходы» last")
        amount.tap()
        amount.typeText("2500")

        app.buttons["new-category"].tap()
        let name = app.textFields["category-name"]
        XCTAssertTrue(name.waitForExistence(timeout: 5))
        name.tap()
        name.typeText("Аренда квартиры\n")
        app.buttons["category-color-health"].tap()
        keep(app, "1-new-income-category")
        app.buttons["save-category"].tap()
        XCTAssertTrue(name.waitForNonExistence(timeout: 5))

        let own = tiles.matching(NSPredicate(format: "label CONTAINS %@", "Аренда квартиры")).firstMatch
        XCTAssertTrue(own.waitForExistence(timeout: 5))
        XCTAssertTrue(own.isSelected, "The new category is chosen for this income")
        XCTAssertFalse(app.buttons["category-groceries"].exists, "Expense categories stay out of the income form")
        keep(app, "2-income-form")
        app.buttons["save-entry"].tap()
        XCTAssertTrue(amount.waitForNonExistence(timeout: 5))

        let row = app.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH %@ AND label CONTAINS %@",
                                                                       "income-summary-", "Аренда квартиры")).firstMatch
        reveal(row, in: app)
        XCTAssertTrue(row.label.filter(\.isNumber).hasPrefix("2500"), row.label)
        keep(app, "3-finance-income")

        // «Категории» in settings: «Расходы / Доходы».
        openCategories(in: app)
        XCTAssertTrue(app.navigationBars["Категории доходов"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["visibility-category-income-other"].exists, "«Прочие доходы» stay")
        XCTAssertFalse(app.buttons["edit-category-groceries"].exists)
        let edit = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@ AND label CONTAINS %@",
                                                    "edit-category-", "Аренда квартиры")).firstMatch
        XCTAssertTrue(edit.waitForExistence(timeout: 5))
        keep(app, "4-income-categories")
        edit.tap()
        let delete = app.buttons["delete-category"]
        reveal(delete, in: app)
        delete.tap()
        let confirm = app.buttons["confirm-delete-category"].firstMatch
        XCTAssertTrue(confirm.waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "Прочие доходы")).firstMatch.exists)
        keep(app, "5-delete-income-category")
        confirm.tap()
        XCTAssertTrue(edit.waitForNonExistence(timeout: 5))

        // A built-in one is hidden from the form.
        let gift = app.buttons["visibility-category-income-gift"]
        XCTAssertTrue(gift.waitForExistence(timeout: 5))
        gift.tap()
        XCTAssertEqual(gift.label, "Показать категорию")
        app.navigationBars.buttons.firstMatch.tap()
        app.buttons["close-settings"].tap()

        let other = app.descendants(matching: .any)["income-summary-income-other"].firstMatch
        reveal(other, in: app)
        XCTAssertFalse(app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", "Аренда квартиры")).firstMatch.exists)
        keep(app, "6-moved-to-other")
        let addAgain = app.buttons["add-finance-income"]
        reveal(addAgain, in: app)
        addAgain.tap()
        XCTAssertTrue(amount.waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["category-income-salary"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["category-income-gift"].exists, "Hidden from the income form")
    }

    /// With «Учитывать доходы» off «Категории» are the expense ones, as before.
    func testWithoutIncomeOnlyExpenseCategories() {
        let app = launch()
        app.buttons["open-settings"].tap()
        let link = app.buttons["open-categories"]
        for _ in 0..<10 where !link.isHittable { app.swipeUp() }
        XCTAssertTrue(link.label.contains("Категории расходов"), link.label)
        link.tap()
        XCTAssertTrue(app.buttons["edit-category-groceries"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.segmentedControls["categories-kind"].exists)
        XCTAssertFalse(app.buttons["edit-category-income-salary"].exists)
    }

    /// The same «+ Новая категория» in the expense form chooses the new category too (it used to stay unchosen).
    func testNewExpenseCategoryIsChosen() {
        let app = launch()
        app.buttons["quick-expense"].firstMatch.tap()
        let amount = app.textFields["entry-amount"]
        XCTAssertTrue(amount.waitForExistence(timeout: 5))
        app.buttons["new-category"].tap()
        let name = app.textFields["category-name"]
        XCTAssertTrue(name.waitForExistence(timeout: 5))
        name.tap()
        name.typeText("Кофе\n")
        app.buttons["save-category"].tap()
        let own = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@ AND label CONTAINS %@", "category-", "Кофе")).firstMatch
        XCTAssertTrue(own.waitForExistence(timeout: 5))
        XCTAssertTrue(own.isSelected)
    }

    private func openCategories(in app: XCUIApplication) {
        app.buttons["open-settings"].tap()
        let link = app.buttons["open-categories"]
        for _ in 0..<10 where !link.isHittable { app.swipeUp() }
        link.tap()
        let kind = app.segmentedControls["categories-kind"]
        XCTAssertTrue(kind.waitForExistence(timeout: 5))
        kind.buttons["Доходы"].tap()
    }

    private func reveal(_ element: XCUIElement, in app: XCUIApplication) {
        let window = app.windows.firstMatch
        let top = window.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.30))
        let bottom = window.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.72))
        _ = element.waitForExistence(timeout: 3)
        for _ in 0..<16 where !element.isHittable || element.frame.maxY > window.frame.maxY - 100 {
            if element.exists && element.frame.midY < window.frame.midY {
                top.press(forDuration: 0.05, thenDragTo: bottom, withVelocity: .slow, thenHoldForDuration: 0.2)
            } else {
                bottom.press(forDuration: 0.05, thenDragTo: top, withVelocity: .slow, thenHoldForDuration: 0.2)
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
