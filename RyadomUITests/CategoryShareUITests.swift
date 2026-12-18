import XCTest

/// Category disclosure, history filtering and scrolling with a long journal.
final class CategoryShareUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    func testRowsShowShareAndExpandToAllCategories() {
        let app = XCUIApplication()
        app.launchArguments = ["-ryadom-ui-testing", "-ryadom-ui-sample"]
        app.launch()
        app.tabBars.buttons.element(boundBy: 1).tap()

        // The sample month: 96,00 of 277,30 BYN went to «Дом».
        let home = app.buttons["operation-summary-home"]
        XCTAssertTrue(home.waitForExistence(timeout: 5))
        XCTAssertTrue(home.label.contains("35"), "The row shows the share: \(home.label)")
        XCTAssertTrue(home.label.contains("%"), "The row shows the share: \(home.label)")
        XCTAssertLessThan(home.frame.height, 44, "Rows are denser than before")
        keep(app, "1-rows")

        let toggle = app.buttons["toggle-expense-categories"]
        let transport = app.buttons["operation-summary-transport"]
        XCTAssertFalse(transport.exists)
        reveal(toggle, in: app)
        toggle.tap()
        reveal(transport, in: app)
        let rows = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "operation-summary-"))
        XCTAssertEqual(rows.count, 5)
        keep(app, "2-expanded")

        reveal(toggle, in: app)
        toggle.tap()
        XCTAssertFalse(transport.exists)
    }

    func testCanScrollBackUpAfterFilteringAllHistory() {
        let app = XCUIApplication()
        app.launchArguments = ["-ryadom-ui-testing", "-ryadom-ui-sample", "-ryadom-ui-long-history", "-AppleLanguages", "(ru)"]
        app.launch()
        app.tabBars.buttons.element(boundBy: 1).tap()

        let period = app.staticTexts["expense-period-date"]
        XCTAssertTrue(period.waitForExistence(timeout: 5))
        let initialPeriod = period.label
        let filters = app.buttons["operation-filters"]
        reveal(filters, in: app)
        filters.tap()
        app.buttons["Вся история"].tap()
        assertOperationCount(8_505, in: app)

        let home = app.buttons["operation-summary-home"]
        filters.tap()
        let categoryMenu = app.buttons["Категория"]
        if categoryMenu.exists { categoryMenu.tap() }
        app.buttons["Дом"].tap()
        assertOperationCount(4_251, in: app)
        app.swipeUp()
        XCTAssertFalse(home.isHittable)
        reveal(home, in: app, scrollingUp: true)
        XCTAssertTrue(home.isSelected)
        reveal(period, in: app, scrollingUp: true)

        reveal(filters, in: app)
        filters.tap()
        if categoryMenu.exists { categoryMenu.tap() }
        app.buttons["Все операции"].tap()
        assertOperationCount(8_505, in: app)

        reveal(home, in: app, scrollingUp: true)
        home.tap()
        assertOperationCount(4_251, in: app)
        XCTAssertEqual(filters.label, "Дом")
        app.swipeUp()
        XCTAssertFalse(home.isHittable)
        reveal(home, in: app, scrollingUp: true)
        XCTAssertTrue(home.isSelected)
        keep(app, "3-selected")
        reveal(period, in: app, scrollingUp: true)
        XCTAssertEqual(period.label, initialPeriod)

        reveal(home, in: app)
        home.tap()
        assertOperationCount(8_505, in: app)
        XCTAssertEqual(filters.label, "Все")
        reveal(home, in: app, scrollingUp: true)
        XCTAssertFalse(home.isSelected)
        reveal(period, in: app, scrollingUp: true)
        XCTAssertEqual(period.label, initialPeriod)
    }

    private func assertOperationCount(_ count: Int, in app: XCUIApplication,
                                      file: StaticString = #filePath, line: UInt = #line) {
        let label = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", "Операций ·")).firstMatch
        XCTAssertTrue(label.isHittable, file: file, line: line)
        XCTAssertEqual(label.label.filter(\.isNumber), String(count), file: file, line: line)
    }

    private func reveal(_ element: XCUIElement, in app: XCUIApplication, scrollingUp: Bool = false,
                        file: StaticString = #filePath, line: UInt = #line) {
        for _ in 0..<8 where !element.isHittable {
            if scrollingUp { app.swipeDown() } else { app.swipeUp() }
        }
        XCTAssertTrue(element.isHittable, "Could not scroll to \(element)", file: file, line: line)
    }

    private func keep(_ app: XCUIApplication, _ name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
