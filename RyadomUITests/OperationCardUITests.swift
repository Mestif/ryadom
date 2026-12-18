import XCTest

/// Owner fixes after the second audit's task 9: the short operation card, «Имя · комментарий» under an operation,
/// and «Удалить категорию». Screenshots in both designs, light and dark, and at AX5.
final class OperationCardUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    private func launch(_ extra: [String] = []) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-ryadom-ui-testing", "-ryadom-ui-sample", "-AppleLanguages", "(ru)", "-AppleLocale", "ru_BY"] + extra
        app.launch()
        return app
    }

    private func row(_ note: String, in app: XCUIApplication) -> XCUIElement {
        app.buttons.matching(identifier: "history-operation").matching(NSPredicate(format: "label CONTAINS %@", note)).firstMatch
    }

    /// History → card → «Редактировать» opens the form; card → «Удалить» deletes with «Отменить».
    func testCardShowsTheOperationAndItsButtons() {
        let app = launch()
        app.tabBars.buttons.element(boundBy: 1).tap()
        let taxi = row("Такси", in: app)
        XCTAssertTrue(taxi.waitForExistence(timeout: 5))
        reach(taxi, in: app)
        XCTAssertTrue(taxi.label.hasPrefix("Транспорт"), "The category first, the comment on the line below: \(taxi.label)")
        taxi.tap()

        let amount = app.staticTexts["operation-card-amount"]
        XCTAssertTrue(amount.waitForExistence(timeout: 5))
        XCTAssertTrue(amount.label.contains("18,80"), amount.label)
        XCTAssertTrue(app.descendants(matching: .any)["operation-card-category"].firstMatch.label.contains("Транспорт"))
        XCTAssertTrue(app.descendants(matching: .any)["operation-card-date"].firstMatch.exists)
        XCTAssertTrue(app.descendants(matching: .any)["operation-card-note"].firstMatch.label.contains("Такси"))
        keep(app, "1-card")

        app.buttons["operation-card-edit"].tap()
        XCTAssertTrue(app.textFields["entry-amount"].waitForExistence(timeout: 5), "«Редактировать» opens the form")
        app.buttons.matching(NSPredicate(format: "label IN %@", ["Отмена", "Отменить", "Закрыть"])).firstMatch.tap()
        XCTAssertTrue(app.textFields["entry-amount"].waitForNonExistence(timeout: 5))

        reach(taxi, in: app)
        taxi.tap()
        let delete = app.buttons["operation-card-delete"]
        XCTAssertTrue(delete.waitForExistence(timeout: 5))
        delete.tap()
        let undo = app.buttons["undo-deletion"]
        XCTAssertTrue(undo.waitForExistence(timeout: 5))
        // «Отменить» lives 3 s: one look that the row is gone, then the tap, so a slow machine does not spend them
        // waiting.
        XCTAssertFalse(taxi.exists, "Deleted at once")
        undo.tap()
        XCTAssertTrue(taxi.waitForExistence(timeout: 5), "«Отменить» brings it back")
    }

    /// «Операции за сегодня» on «Сегодня» open the same card.
    func testRecentOperationOpensTheCard() {
        let app = launch()
        let recent = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "Продукты на неделю")).firstMatch
        XCTAssertTrue(recent.waitForExistence(timeout: 5))
        reach(recent, in: app)
        recent.tap()
        XCTAssertTrue(app.buttons["operation-card-edit"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.textFields["entry-amount"].exists, "The card, not the form")
        app.buttons["close-operation-card"].tap()
        XCTAssertTrue(app.buttons["operation-card-edit"].waitForNonExistence(timeout: 5))
    }

    /// A long comment ends in «…»: the row is as tall as one with a short comment.
    func testLongCommentKeepsTheRowHeight() {
        let app = launch()
        app.buttons["quick-expense"].firstMatch.tap()
        let amount = app.textFields["entry-amount"]
        XCTAssertTrue(amount.waitForExistence(timeout: 5))
        amount.tap()
        amount.typeText("12")
        app.buttons["category-transport"].firstMatch.tap()
        let note = app.textFields["entry-note"]
        reach(note, in: app)
        note.tap()
        note.typeText("Очень длинный комментарий про поездку на дачу с остановкой у рынка и у заправки")
        app.buttons["save-entry"].tap()
        XCTAssertTrue(amount.waitForNonExistence(timeout: 5))

        app.tabBars.buttons.element(boundBy: 1).tap()
        let long = row("Очень длинный", in: app)
        let short = row("Такси", in: app)
        XCTAssertTrue(long.waitForExistence(timeout: 5))
        reach(long, in: app)
        reach(short, in: app)
        XCTAssertEqual(long.frame.height, short.frame.height, accuracy: 1, "One line for the comment, however long")
        keep(app, "2-long-comment")
    }

    /// Settings → Категории: a new category with nothing in it goes at once; a built-in one asks, then hides.
    func testDeletingCategories() {
        let app = launch()
        app.buttons["open-settings"].tap()
        let categories = app.buttons["open-categories"]
        reach(categories, in: app)
        categories.tap()

        app.buttons["categories-new"].tap()
        let name = app.textFields["category-name"]
        XCTAssertTrue(name.waitForExistence(timeout: 5))
        name.tap()
        name.typeText("Спорт")
        app.buttons["save-category"].tap()
        let sport = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@ AND label CONTAINS %@", "edit-category-", "Спорт")).firstMatch
        XCTAssertTrue(sport.waitForExistence(timeout: 5))
        reach(sport, in: app)
        sport.tap()
        let delete = app.buttons["delete-category"]
        reach(delete, in: app)
        keep(app, "3-editor")
        delete.tap()
        XCTAssertTrue(sport.waitForNonExistence(timeout: 5), "An empty category goes without asking")

        let groceries = app.buttons["edit-category-groceries"]
        reach(groceries, in: app)
        groceries.tap()
        reach(delete, in: app)
        delete.tap()
        let confirmations = app.buttons.matching(identifier: "confirm-delete-category")
        XCTAssertTrue(confirmations.firstMatch.waitForExistence(timeout: 5))
        keep(app, "4-confirm-built-in")
        // The dialog is a popover over the button: one of its copies takes the tap.
        let confirm = confirmations.allElementsBoundByIndex.first(where: \.isHittable)
        XCTAssertNotNil(confirm)
        confirm?.tap()
        XCTAssertTrue(groceries.waitForExistence(timeout: 5), "A built-in category stays in the list, hidden")
        XCTAssertTrue(groceries.label.contains("Скрыта в формах"), groceries.label)

        // «Другое» has no delete button.
        let other = app.buttons["edit-category-other"]
        reach(other, in: app)
        other.tap()
        XCTAssertTrue(app.textFields["category-name"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["delete-category"].exists)
    }

    /// The card in both designs, light and dark, and at AX5.
    func testCardInEveryLook() {
        for (design, theme, size) in [("confident", "original", "L"), ("calmBank", "midnight", "L"),
                                      ("confident", "midnight", "AccessibilityXXXL"), ("calmBank", "coast", "AccessibilityXXXL")] {
            let app = launch(["-ryadom.design", design, "-ryadom.theme", theme,
                              "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategory\(size)"])
            app.tabBars.buttons.element(boundBy: 1).tap()
            // At AX5 the history is built only once it scrolls into view.
            XCTAssertTrue(app.staticTexts["expense-period-date"].waitForExistence(timeout: 5))
            let gift = row("Подарок", in: app)
            reach(gift, in: app)
            keep(app, "5-row-\(design)-\(theme)-\(size)")
            gift.tap()
            let edit = app.buttons["operation-card-edit"]
            XCTAssertTrue(edit.waitForExistence(timeout: 5), "\(design) \(theme) \(size)")
            sleep(1)
            keep(app, "5-card-\(design)-\(theme)-\(size)")
            XCTAssertTrue(edit.isHittable, "\(design) \(theme) \(size): «Редактировать» in reach")
            XCTAssertTrue(app.buttons["operation-card-delete"].isHittable, "\(design) \(theme) \(size): «Удалить» in reach")
            app.terminate()
        }
    }

    /// An operation with every line (account, «Повторяется», a long comment): the sheet opens tall enough that the
    /// last line sits above «Редактировать» and «Удалить»; at AX5 it scrolls there and is still above them.
    func testEveryLineAboveTheButtons() {
        for (design, theme, size) in [("confident", "original", "L"), ("calmBank", "midnight", "L"),
                                      ("calmBank", "original", "L"), ("confident", "midnight", "AccessibilityXXXL"),
                                      ("calmBank", "coast", "AccessibilityXXXL")] {
            let look = "\(design) \(theme) \(size)"
            let app = launch(["-ryadom-ui-full-operation", "-ryadom.design", design, "-ryadom.theme", theme,
                              "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategory\(size)"])
            let operation = app.buttons.matching(identifier: "today-operation")
                .matching(NSPredicate(format: "label CONTAINS %@", "Интернет")).firstMatch
            XCTAssertTrue(operation.waitForExistence(timeout: 5), look)
            reach(operation, in: app)
            operation.tap()
            let edit = app.buttons["operation-card-edit"]
            XCTAssertTrue(edit.waitForExistence(timeout: 5), look)
            sleep(1)
            for id in ["operation-card-account", "operation-card-recurring", "operation-card-note"] {
                XCTAssertTrue(app.descendants(matching: .any)[id].firstMatch.exists, "\(look): \(id)")
            }
            let note = app.descendants(matching: .any)["operation-card-note"].firstMatch
            let ceiling = min(edit.frame.minY, app.buttons["operation-card-delete"].frame.minY)
            if size == "L" {
                keep(app, "6-full-\(design)-\(theme)-\(size)")
                XCTAssertLessThanOrEqual(note.frame.maxY, ceiling + 0.5, "\(look): the comment is above the buttons without scrolling")
            } else {
                for _ in 0..<12 where note.frame.maxY > ceiling + 0.5 {
                    app.swipeUp(velocity: .slow)
                }
                keep(app, "6-full-\(design)-\(theme)-\(size)")
                XCTAssertLessThanOrEqual(note.frame.maxY, ceiling + 0.5, "\(look): scrolled, the comment ends above the buttons")
            }
            XCTAssertTrue(edit.isHittable, look)
            app.terminate()
        }
    }

    // MARK: Helpers

    private func reach(_ element: XCUIElement, in app: XCUIApplication) {
        var swipes = 0
        while !element.isHittable && swipes < 25 {
            let below = element.exists ? element.frame.midY > app.windows.firstMatch.frame.midY : true
            if below { app.swipeUp() } else { app.swipeDown() }
            swipes += 1
        }
        if swipes > 0 { sleep(1) }
        XCTAssertTrue(element.isHittable, "\(element) is reachable")
    }

    private func keep(_ app: XCUIApplication, _ name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
