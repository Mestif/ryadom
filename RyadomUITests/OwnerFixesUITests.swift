import XCTest

/// Owner's fixes: «Последние операции → Все» opens the full history over «Сегодня»,
/// and the «Списки» card is a light card of the page, not a copy of the finance card.
final class OwnerFixesUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    func testAllOperationsOpensTheFullHistoryAndComesBack() {
        let app = launch([])
        let all = app.buttons["today-all-operations"]
        XCTAssertTrue(all.waitForExistence(timeout: UIWait.launch))
        for _ in 0..<6 where !all.isHittable { app.swipeUp() }
        all.tap()

        let bar = app.navigationBars["Все операции"]
        XCTAssertTrue(bar.waitForExistence(timeout: 5), "The history opens on its own page")
        XCTAssertTrue(app.buttons["operation-filters"].waitForExistence(timeout: 5), "With the history's filters")
        let count = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Операций ·'")).firstMatch
        XCTAssertTrue(count.waitForExistence(timeout: 5), "Every date, not only this month")
        XCTAssertFalse(app.buttons["expense-period-menu"].exists, "No finance card on the history page")
        keep(app, "all-operations")

        let back = bar.buttons.firstMatch
        if back.exists { back.tap() } else { app.buttons["Готово"].tap() }
        XCTAssertTrue(all.waitForExistence(timeout: 5), "Back on «Сегодня»")
        XCTAssertFalse(bar.exists)
        XCTAssertTrue(app.buttons["open-inbox"].exists, "Still on «Сегодня», not «Финансы»")
    }

    func testListCardSitsLikeTheOtherCards() {
        var shots = 0
        for design in ["confident", "calmBank"] {
            for (theme, colour) in [("original", "theme"), ("original", "peach"), ("midnight", "graphite")] {
                let app = launch(["-ryadom.design", design, "-ryadom.theme", theme, "-ryadom.financeCardTint.\(design)", colour])
                app.tabBars.buttons.element(boundBy: 3).tap()
                let cells = app.collectionViews.firstMatch.cells
                let card = cells.containing(.button, identifier: "select-shopping-list").firstMatch
                let items = cells.containing(.button, identifier: "shopping-checked").firstMatch
                XCTAssertTrue(card.waitForExistence(timeout: UIWait.launch), "\(design) \(theme)")
                let window = app.windows.firstMatch.frame
                XCTAssertGreaterThanOrEqual(card.frame.minX - window.minX, 12, "A side margin, not edge to edge")
                XCTAssertGreaterThanOrEqual(window.maxX - card.frame.maxX, 12, "A side margin, not edge to edge")
                if items.exists {
                    XCTAssertEqual(card.frame.minX, items.frame.minX, accuracy: 1, "Same side margins: \(design) \(theme)")
                    XCTAssertEqual(card.frame.width, items.frame.width, accuracy: 1, "Same width: \(design) \(theme)")
                }
                keep(app, "lists-\(design)-\(theme)-\(colour)")
                shots += 1
                app.terminate()
            }
        }
        XCTAssertEqual(shots, 6)
    }

    func testListCardAtLargestText() {
        for design in ["confident", "calmBank"] {
            let app = launch(["-ryadom.design", design, "-ryadom.theme", "midnight",
                              "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"])
            app.tabBars.buttons.element(boundBy: 3).tap()
            let select = app.buttons["select-shopping-list"].firstMatch
            XCTAssertTrue(select.waitForExistence(timeout: UIWait.launch))
            XCTAssertTrue(app.buttons["new-list"].firstMatch.exists)
            XCTAssertLessThanOrEqual(select.frame.maxX, app.windows.firstMatch.frame.maxX + 1)
            keep(app, "lists-\(design)-ax5")
            app.terminate()
        }
    }

    /// «Изменить список → Цвет»: the choice is kept, in both designs, a dark theme, at AX5 and in en/es.
    func testListColourIsChosenInTheEditor() {
        let runs: [(String, [String])] = [
            ("confident", ["-ryadom.design", "confident"]),
            ("calm-midnight", ["-ryadom.design", "calmBank", "-ryadom.theme", "midnight"]),
            ("ax5", ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]),
        ]
        for (index, (name, extra)) in runs.enumerated() {
            let app = launch(extra)
            app.tabBars.buttons.element(boundBy: 3).tap()
            openEditor(app)
            let colour = ["mint", "lilac", "sky"][index]
            let swatch = app.buttons["list-color-\(colour)"]
            for _ in 0..<4 where !swatch.isHittable { app.swipeUp() }
            XCTAssertTrue(app.buttons["list-color-peach"].isSelected, "\(name): an old list starts peach")
            swatch.tap()
            XCTAssertTrue(swatch.isSelected, name)
            keep(app, "list-colour-editor-\(name)")
            app.buttons["save-list"].tap()
            XCTAssertTrue(app.buttons["select-shopping-list"].firstMatch.waitForExistence(timeout: 5))
            keep(app, "list-colour-card-\(name)")
            openEditor(app)
            XCTAssertTrue(app.buttons["list-color-\(colour)"].isSelected, "\(name): the colour is kept")
            app.terminate()
        }
        for (language, title) in [("en", "Mint"), ("es", "Menta")] {
            let app = XCUIApplication()
            app.launchArguments = ["-ryadom-ui-testing", "-ryadom-ui-sample", "-AppleLanguages", "(\(language))"]
            app.launch()
            app.tabBars.buttons.element(boundBy: 3).tap()
            openEditor(app)
            XCTAssertEqual(app.buttons["list-color-mint"].label, title, language)
            app.terminate()
        }
    }

    private func openEditor(_ app: XCUIApplication) {
        let actions = app.buttons["shopping-list-actions"].firstMatch
        XCTAssertTrue(actions.waitForExistence(timeout: UIWait.launch))
        actions.tap()
        let edit = app.buttons.matching(NSPredicate(format: "label IN %@", ["Изменить список", "Edit list", "Editar lista"])).firstMatch
        XCTAssertTrue(edit.waitForExistence(timeout: 5))
        edit.tap()
        XCTAssertTrue(app.buttons["list-color-peach"].waitForExistence(timeout: 5))
    }

    private func launch(_ extra: [String]) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-ryadom-ui-testing", "-ryadom-ui-sample", "-AppleLanguages", "(ru)"] + extra
        app.launch()
        return app
    }

    private func keep(_ app: XCUIApplication, _ name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
