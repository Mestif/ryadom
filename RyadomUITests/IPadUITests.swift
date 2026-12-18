import XCTest

/// Key iPad scenarios on the iPad simulators («iPad Pro 13 Ревизия», «iPad mini Ревизия»); skipped on an iPhone.
/// A window at least 900 pt wide shows «Финансы» and «Отчёты» in two columns, a narrower one looks like the iPhone.
final class IPadUITests: XCTestCase {
    private let tabs = ["Сегодня", "Финансы", "Напоминания", "Списки"]

    override func setUpWithError() throws {
        continueAfterFailure = false
        try XCTSkipUnless(UIDevice.current.userInterfaceIdiom == .pad, "iPad only")
        XCUIDevice.shared.orientation = .portrait
    }

    override func tearDown() {
        XCUIDevice.shared.orientation = .portrait
    }

    func testAddExpenseAndOpenSettings() {
        let app = launch()
        app.buttons["quick-expense"].firstMatch.tap()
        let amount = app.textFields["entry-amount"]
        XCTAssertTrue(amount.waitForExistence(timeout: 5))
        amount.tap()
        amount.typeText("4321")
        app.buttons["category-groceries"].firstMatch.tap()
        app.buttons["save-entry"].tap()
        XCTAssertTrue(amount.waitForNonExistence(timeout: 5))

        open(tab: 1, in: app)
        let search = app.textFields["operation-search"]
        XCTAssertTrue(reach(search, in: app))
        search.tap()
        search.typeText("4321\n")
        // The row reads «−4.321,00 BYN» or «4 321,00 ₽» depending on the region's grouping.
        let saved = app.buttons.matching(NSPredicate(format: "identifier == 'history-operation' AND label MATCHES %@", ".*4\\D?321,00.*")).firstMatch
        XCTAssertTrue(saved.waitForExistence(timeout: 5))

        app.buttons["open-settings"].firstMatch.tap()
        let appearance = app.buttons["open-appearance"]
        XCTAssertTrue(reach(appearance, in: app))
        appearance.tap()
        XCTAssertTrue(app.descendants(matching: .any)["design-confident"].firstMatch.waitForExistence(timeout: 5)
                      || app.navigationBars.element(boundBy: 0).waitForExistence(timeout: 5))
        snapshot(app, "settings-appearance")
    }

    /// With income on, Finance's «Доходы» section sits in the overview column as it is.
    func testFinanceAndReportsColumnsInBothOrientations() {
        let app = launch(["-ryadom-ui-income"])
        for orientation in [UIDeviceOrientation.portrait, .landscapeLeft] {
            XCUIDevice.shared.orientation = orientation
            sleep(1)
            let name = orientation == .portrait ? "portrait" : "landscape"
            let wide = app.windows.firstMatch.frame.width >= 900

            open(tab: 1, in: app)
            let overview = app.descendants(matching: .any)["finance-overview-column"].firstMatch
            let history = app.descendants(matching: .any)["finance-history-column"].firstMatch
            if wide {
                XCTAssertTrue(history.waitForExistence(timeout: 5), "\(name): no history column")
                XCTAssertTrue(overview.exists)
                XCTAssertLessThan(overview.frame.maxX, history.frame.minX + 1, "\(name): columns overlap")
                XCTAssertTrue(app.textFields["operation-search"].isHittable, "\(name): history is not beside the card")
                let income = app.descendants(matching: .any)["income-period-total"].firstMatch
                // Scrolled on the overview column itself: the middle of the window is the gap between columns.
                XCTAssertTrue(reach(income, in: app, scrolling: overview), "\(name): no «Доходы» section")
                XCTAssertLessThan(income.frame.maxX, history.frame.minX + 1, "\(name): «Доходы» is not in the overview column")
                snapshot(app, "finance-income-\(name)")
                for _ in 0..<4 { overview.swipeDown() }
            } else {
                XCTAssertFalse(history.waitForExistence(timeout: 2), "\(name): two columns in a narrow window")
            }
            snapshot(app, "finance-\(name)")

            let reports = app.buttons["open-reports"]
            XCTAssertTrue(reach(reports, in: app, scrolling: wide ? overview : nil))
            reports.tap()
            let year = app.descendants(matching: .any)["reports-year-column"].firstMatch
            let comparison = app.descendants(matching: .any)["reports-comparison-column"].firstMatch
            XCTAssertTrue(app.buttons["close-reports"].waitForExistence(timeout: 5))
            if wide {
                XCTAssertTrue(comparison.waitForExistence(timeout: 5), "\(name): no comparison column")
                XCTAssertLessThan(year.frame.maxX, comparison.frame.minX + 1)
            } else {
                XCTAssertFalse(comparison.exists)
            }
            snapshot(app, "reports-\(name)")
            app.buttons["close-reports"].tap()
            XCTAssertTrue(app.buttons["close-reports"].waitForNonExistence(timeout: 5))
        }
    }

    func testTabSnapshotsInBothOrientations() {
        let app = launch()
        for orientation in [UIDeviceOrientation.portrait, .landscapeLeft] {
            XCUIDevice.shared.orientation = orientation
            sleep(1)
            for index in tabs.indices {
                open(tab: index, in: app)
                sleep(1)
                snapshot(app, "tab\(index)-\(orientation == .portrait ? "portrait" : "landscape")")
            }
        }
    }

    private func launch(_ extra: [String] = []) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-ryadom-ui-testing", "-ryadom-ui-sample", "-AppleLanguages", "(ru)"] + extra
        app.launch()
        XCTAssertTrue(app.buttons["quick-expense"].firstMatch.waitForExistence(timeout: UIWait.launch))
        return app
    }

    /// iPadOS puts the tabs at the top; they are found by title there and by position in a bottom bar.
    private func open(tab index: Int, in app: XCUIApplication) {
        let bar = app.tabBars.buttons
        if bar.count > index {
            bar.element(boundBy: index).tap()
        } else {
            app.buttons[tabs[index]].firstMatch.tap()
        }
    }

    private func reach(_ element: XCUIElement, in app: XCUIApplication, scrolling area: XCUIElement? = nil) -> Bool {
        for _ in 0..<8 {
            if element.exists, element.isHittable { return true }
            (area ?? app).swipeUp()
            sleep(1)
        }
        return element.exists && element.isHittable
    }

    private func snapshot(_ app: XCUIApplication, _ name: String) {
        let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        shot.name = "ipad-\(name)"
        shot.lifetime = .keepAlways
        add(shot)
    }
}
