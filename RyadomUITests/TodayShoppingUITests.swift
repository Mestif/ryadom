import XCTest

final class TodayShoppingUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    func testStackFollowsRecentActivityAndOpensTheChosenList() {
        let app = launch()
        let folded = app.buttons["home-shopping"]
        folded.scrolledIntoView(in: app)
        XCTAssertTrue(folded.label.contains("Покупки"), folded.label)
        XCTAssertTrue(folded.label.contains("Осталось · 3"), folded.label)
        XCTAssertEqual(folded.value as? String, "Ещё 1")
        XCTAssertLessThanOrEqual(folded.frame.height, 60)

        let rows = app.buttons.matching(identifier: "home-shopping-row")
        let heading = app.buttons["home-shopping-heading"]
        folded.tap()
        heading.shows()
        XCTAssertEqual(rows.count, 2)
        XCTAssertTrue(rows.element(boundBy: 0).label.contains("Покупки"))
        XCTAssertTrue(rows.element(boundBy: 1).label.contains("Продукты"))
        XCTAssertTrue(rows.element(boundBy: 1).label.contains("Осталось · 3"))

        heading.tap()
        folded.shows()
        heading.goes()
        XCTAssertEqual(rows.count, 0)
        folded.tap()
        let shopping = rows.matching(NSPredicate(format: "label CONTAINS %@", "Покупки")).firstMatch
        shopping.scrolledIntoView(in: app)
        shopping.tap()
        let switcher = app.buttons["select-shopping-list"]
        switcher.shows()
        XCTAssertTrue((switcher.value as? String ?? "").hasPrefix("Покупки"))
        app.buttons["shopping-Батарейки"].shows()
    }

    func testSettingShowsAllPendingListsWithoutExpanding() {
        let app = launch()
        app.buttons["open-settings"].tap()
        let appearance = app.buttons["open-appearance"]
        appearance.scrolledIntoView(in: app)
        appearance.tap()
        let style = app.segmentedControls["today-shopping-style"]
        style.scrolledIntoView(in: app)
        XCTAssertTrue(style.buttons["Стопкой"].isSelected)
        style.buttons["Все сразу"].tap()
        XCTAssertTrue(style.buttons["Все сразу"].isSelected)
        app.navigationBars.buttons.firstMatch.tap()
        app.buttons["close-settings"].tap()

        let rows = app.buttons.matching(identifier: "home-shopping-row")
        rows.firstMatch.scrolledIntoView(in: app)
        XCTAssertEqual(rows.count, 2)
        XCTAssertFalse(app.buttons["home-shopping-heading"].exists)
        XCTAssertFalse(app.buttons["home-shopping"].exists)
    }

    private func launch() -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-ryadom-ui-testing", "-ryadom-ui-sample", "-ryadom-ui-shopping-stack",
                               "-AppleLanguages", "(ru)", "-AppleLocale", "ru_BY"]
        app.launch()
        return app
    }
}
