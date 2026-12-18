import XCTest

/// «Общий активный список»: news from the partner in another list is a small dot in the list switcher only.
/// `-ryadom-ui-list-news` adds two items by «Партнёр» to «Покупки» while «Продукты» is the active list.
final class ActiveListUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    func testDotInTheSwitcherGoesOutOnceTheListIsOpen() {
        let app = launch(["-ryadom.design", "confident"])
        XCTAssertTrue(app.buttons["home-shopping"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["list-news"].exists, "No line on «Сегодня»")

        app.tabBars.buttons.element(boundBy: 3).tap()
        let switcher = app.buttons["select-shopping-list"]
        XCTAssertTrue(switcher.waitForExistence(timeout: 5))
        XCTAssertTrue((switcher.value as? String ?? "").hasPrefix("Продукты"))
        switcher.tap()
        let marked = app.buttons["Покупки, есть новое"]
        XCTAssertTrue(marked.waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["Продукты, есть новое"].exists)
        keep(app, "switcher-dot")
        marked.tap()
        XCTAssertTrue((switcher.value as? String ?? "").hasPrefix("Покупки"), switcher.value as? String ?? "")

        // Open once on this phone: the dot is gone, also after going back to the other list.
        switcher.tap()
        let produce = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Продукты")).firstMatch
        XCTAssertTrue(produce.waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["Покупки, есть новое"].exists)
        produce.tap()
        switcher.tap()
        XCTAssertTrue(app.buttons["Покупки"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["Покупки, есть новое"].exists)
    }

    func testSwitcherInEveryDesignAndAtAccessibilitySizes() {
        for design in ["confident", "calmBank"] {
            let app = launch(["-ryadom.design", design])
            openSwitcher(app)
            XCTAssertTrue(app.buttons["Покупки, есть новое"].waitForExistence(timeout: 5), design)
            keep(app, "switcher-\(design)")
            app.terminate()
        }
        let app = launch(["-ryadom.theme", "midnight",
                          "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"])
        openSwitcher(app)
        XCTAssertTrue(app.buttons["Покупки, есть новое"].waitForExistence(timeout: 5))
        keep(app, "switcher-ax5")
    }

    private func openSwitcher(_ app: XCUIApplication) {
        app.tabBars.buttons.element(boundBy: 3).tap()
        let switcher = app.buttons["select-shopping-list"]
        XCTAssertTrue(switcher.waitForExistence(timeout: 5))
        keep(app, "lists")
        switcher.tap()
    }

    private func launch(_ extra: [String]) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-ryadom-ui-testing", "-ryadom-ui-sample", "-ryadom-ui-list-news", "-AppleLanguages", "(ru)"] + extra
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
