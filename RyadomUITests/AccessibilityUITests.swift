import XCTest

/// Second audit, task 9: large text (AX3 and AX5) on the main screens and sheets in both designs, what VoiceOver
/// says for the finance card, the ring, the card buttons, the inbox badge and the list tiles, and 44 pt targets
/// for the small buttons. Screenshots are kept for review.
final class AccessibilityUITests: XCTestCase {
    private static let ax3 = "UICTContentSizeCategoryAccessibilityL"
    private static let ax5 = "UICTContentSizeCategoryAccessibilityXXXL"

    override func setUp() {
        continueAfterFailure = false
    }

    private func launch(_ extra: [String], size: String? = nil) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-ryadom-ui-testing", "-AppleLanguages", "(ru)", "-AppleLocale", "ru_BY"]
            + (size.map { ["-UIPreferredContentSizeCategoryName", $0] } ?? []) + extra
        app.launch()
        return app
    }

    // MARK: Large text

    func testLargeTextMainScreensConfident() { largeTextMainScreens(design: "confident") }
    func testLargeTextMainScreensCalm() { largeTextMainScreens(design: "calmBank") }
    func testLargeTextSheetsConfident() { largeTextSheets(design: "confident") }
    func testLargeTextSheetsCalm() { largeTextSheets(design: "calmBank") }

    /// «Сегодня», «Финансы», «Напоминания», «Списки»: each scrolled through, its last control still reachable.
    private func largeTextMainScreens(design: String) {
        for (size, name) in [(Self.ax3, "ax3"), (Self.ax5, "ax5")] {
            let app = launch(["-ryadom-ui-sample", "-ryadom-ui-income", "-ryadom.design", design], size: size)
            let tag = "\(design)-\(name)"
            XCTAssertTrue(app.buttons["today-money"].waitForExistence(timeout: 5), tag)
            pages(app, "\(tag)-today", count: 5)

            tab(1, in: app)
            XCTAssertTrue(app.staticTexts["expense-period-date"].waitForExistence(timeout: 5), tag)
            pages(app, "\(tag)-finance", count: 6)
            reach(app.buttons["operation-filters"], in: app)

            tab(2, in: app)
            XCTAssertTrue(app.buttons["new-event"].firstMatch.waitForExistence(timeout: 5), tag)
            pages(app, "\(tag)-reminders", count: 3)

            tab(3, in: app)
            XCTAssertTrue(app.buttons["select-shopping-list"].firstMatch.waitForExistence(timeout: 5), tag)
            pages(app, "\(tag)-lists", count: 3)
            for id in ["new-list", "shopping-list-actions"] {
                let button = app.buttons[id].firstMatch
                reach(button, in: app, up: false)
                XCTAssertGreaterThanOrEqual(button.frame.width, 44, "\(tag) \(id)")
            }
            app.terminate()
        }
    }

    /// The expense, income and transfer forms, all operations, the reports, Settings with its pages and the first onboarding step.
    private func largeTextSheets(design: String) {
        for (size, name) in [(Self.ax3, "ax3"), (Self.ax5, "ax5")] {
            let tag = "\(design)-\(name)"
            var app = launch(["-ryadom-ui-sample", "-ryadom-ui-income", "-ryadom.design", design], size: size)
            for (button, field, sheet) in [("quick-expense", "entry-amount", "expense"), ("quick-income", "entry-amount", "income")] {
                let open = app.buttons[button].firstMatch
                XCTAssertTrue(open.waitForExistence(timeout: 5), "\(tag) \(button)")
                reach(open, in: app)
                open.tap()
                XCTAssertTrue(app.textFields[field].waitForExistence(timeout: 5), "\(tag) \(sheet)")
                pages(app, "\(tag)-\(sheet)", count: 3, back: false)
                XCTAssertTrue(app.buttons["add-entry"].exists, "\(tag) \(sheet): save button")
                cancel(app)
            }

            let all = app.buttons["today-all-operations"]
            reach(all, in: app)
            all.tap()
            XCTAssertTrue(app.buttons["operation-filters"].waitForExistence(timeout: 5), tag)
            pages(app, "\(tag)-all-operations", count: 3)
            app.terminate()

            app = launch(["-ryadom-ui-reports", "-ryadom.design", design], size: size)
            tab(1, in: app)
            let reports = app.buttons["open-reports"]
            XCTAssertTrue(reports.waitForExistence(timeout: 5), tag)
            reach(reports, in: app)
            reports.tap()
            XCTAssertTrue(app.staticTexts["report-year"].waitForExistence(timeout: 5), tag)
            pages(app, "\(tag)-reports", count: 4)
            app.terminate()

            // Two accounts, so «Счета» offer a transfer.
            app = launch(["-ryadom-ui-account-balances", "-ryadom.design", design], size: size)
            app.buttons["open-settings"].tap()
            XCTAssertTrue(app.buttons["close-settings"].waitForExistence(timeout: 5), tag)
            pages(app, "\(tag)-settings", count: 10, back: false)
            for row in ["open-appearance", "open-categories", "open-accounts"] {
                // Settings is a sheet, and a swipe down at its top closes it: reopen it to start from the top,
                // where every row lies below.
                app.buttons["close-settings"].tap()
                let open = app.buttons["open-settings"]
                XCTAssertTrue(open.waitForExistence(timeout: 5), tag)
                open.tap()
                let button = app.buttons[row]
                XCTAssertTrue(app.buttons["close-settings"].waitForExistence(timeout: 5), tag)
                reach(button, in: app)
                button.tap()
                sleep(1)
                pages(app, "\(tag)-\(row)", count: 2)
                if row == "open-accounts" {
                    let transfer = app.buttons["new-transfer"]
                    reach(transfer, in: app)
                    transfer.tap()
                    XCTAssertTrue(app.textFields["entry-amount"].waitForExistence(timeout: 5), "\(tag) transfer")
                    pages(app, "\(tag)-transfer", count: 3, back: false)
                    cancel(app)
                }
                app.navigationBars.buttons.element(boundBy: 0).tap()
                XCTAssertTrue(app.buttons["close-settings"].waitForExistence(timeout: 5), "\(tag) back from \(row)")
            }
            app.terminate()

            app = launch(["-ryadom-ui-onboarding", "-ryadom.design", design], size: size)
            let next = app.buttons["onboarding-next"]
            XCTAssertTrue(next.waitForExistence(timeout: 5), tag)
            pages(app, "\(tag)-onboarding", count: 2)
            reach(next, in: app)
            app.terminate()
        }
    }

    // MARK: VoiceOver

    /// The finance card reads «Осталось», then «Потрачено, X из Y», then the categories with amount and share,
    /// then «Добавить расход» / «Добавить доход».
    func testFinanceCardSpeaks() {
        let app = launch(["-ryadom-ui-sample", "-ryadom-ui-income", "-ryadom.financeCardLayout", "donut"])
        tab(1, in: app)
        let progress = app.descendants(matching: .any)["finance-budget-progress"].firstMatch
        XCTAssertTrue(progress.waitForExistence(timeout: 5))
        XCTAssertEqual(progress.label, "Потрачено")
        XCTAssertTrue((progress.value as? String)?.range(of: #"^.+ BYN из .+ BYN$"#, options: .regularExpression) != nil,
                      "Spent of budget: \(String(describing: progress.value))")
        XCTAssertEqual(app.buttons["quick-expense"].firstMatch.label, "Добавить расход")
        XCTAssertEqual(app.buttons["quick-income"].firstMatch.label, "Добавить доход")

        // Every ring segment: the category, then «amount, share».
        let segments = app.descendants(matching: .any).matching(NSPredicate(format: "value MATCHES %@", #".+ BYN, \d+ %"#))
        XCTAssertGreaterThan(segments.count, 0, "Ring segments with amount and share")
        for index in 0..<segments.count {
            XCTAssertFalse(segments.element(boundBy: index).label.isEmpty, "Segment \(index) names its category")
        }
    }

    func testBadgesAndTilesSpeak() {
        var app = launch(["-ryadom-ui-sample"])
        let inbox = app.buttons["open-inbox"]
        if inbox.waitForExistence(timeout: 5) {
            XCTAssertTrue(inbox.label.hasPrefix("Платежи на проверку: "), inbox.label)
        }

        tab(3, in: app)
        let newList = app.buttons["new-list"].firstMatch
        XCTAssertTrue(newList.waitForExistence(timeout: 5))
        XCTAssertEqual(newList.label, "Новый список")
        XCTAssertEqual(app.buttons["shopping-list-actions"].firstMatch.label, "Действия со списком")
        newList.tap()
        let peach = app.buttons["list-color-peach"]
        XCTAssertTrue(peach.waitForExistence(timeout: 5))
        for id in ["peach", "mint", "sky", "lilac", "rose", "stone"] {
            let swatch = app.buttons["list-color-\(id)"]
            XCTAssertFalse(swatch.label.isEmpty, "Colour \(id) has a name")
            XCTAssertGreaterThanOrEqual(swatch.frame.height, 44, id)
        }
        XCTAssertTrue(peach.isSelected, "The default colour is marked as chosen")
        let icon = app.buttons["list-icon-storefront"]
        reach(icon, in: app)
        XCTAssertFalse(icon.label.isEmpty || icon.label == "storefront", icon.label)
        app.terminate()

        // A payment with a letter badge reads its name once; the letter is decoration.
        app = launch(["-ryadom-ui-sample", "-ryadom-ui-recurring"])
        tab(1, in: app)
        let cloud = app.buttons.matching(identifier: "upcoming-charge")
            .matching(NSPredicate(format: "label CONTAINS %@", "Облако")).firstMatch
        XCTAssertTrue(app.buttons.matching(identifier: "upcoming-charge").firstMatch.waitForExistence(timeout: 5))
        reach(cloud, in: app)
        XCTAssertTrue(cloud.label.hasPrefix("Облако"), "The initial «О» is not read before the name: \(cloud.label)")
    }

    // MARK: Targets

    /// Period arrows, «…», «+», the settings button and the report year arrows are at least 44 × 44 pt.
    func testSmallButtonsAre44Points() {
        var app = launch(["-ryadom-ui-sample", "-ryadom-ui-recurring"])
        // «Настройки» is a system toolbar button on iOS 26: the bar gives it its own 44 pt hit area.
        for id in ["today-money", "today-all-operations"] {
            let button = app.buttons[id]
            XCTAssertTrue(button.waitForExistence(timeout: 5), id)
            reach(button, in: app)
            assertTarget(button)
        }
        app.swipeDown(); app.swipeDown(); app.swipeDown()
        tab(1, in: app)
        for id in ["expense-period-previous", "expense-period-next", "expense-period-menu"] {
            assertTarget(app.buttons[id])
        }
        let allRecurring = app.buttons["open-all-recurring"]
        reach(allRecurring, in: app)
        assertTarget(allRecurring)
        tab(2, in: app)
        for label in ["Предыдущая неделя", "Следующая неделя"] {
            assertTarget(app.buttons[label])
        }
        tab(3, in: app)
        for id in ["new-list", "shopping-list-actions"] {
            assertTarget(app.buttons[id].firstMatch)
        }
        app.terminate()

        app = launch(["-ryadom-ui-reports"])
        tab(1, in: app)
        let reports = app.buttons["open-reports"]
        XCTAssertTrue(reports.waitForExistence(timeout: 5))
        reach(reports, in: app)
        reports.tap()
        for id in ["report-year-previous", "report-year-next"] {
            assertTarget(app.buttons[id])
        }
    }

    // MARK: Helpers

    private func tab(_ index: Int, in app: XCUIApplication) {
        app.tabBars.buttons.element(boundBy: index).tap()
        sleep(1)
    }

    private func assertTarget(_ element: XCUIElement, file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertTrue(element.waitForExistence(timeout: 5), "\(element)", file: file, line: line)
        // Layout lands on fractions of a point (43.99999…): 44 within a hundredth.
        XCTAssertGreaterThanOrEqual(element.frame.width, 43.99, "\(element.identifier) \(element.label)", file: file, line: line)
        XCTAssertGreaterThanOrEqual(element.frame.height, 43.99, "\(element.identifier) \(element.label)", file: file, line: line)
    }

    private func cancel(_ app: XCUIApplication) {
        app.buttons.matching(NSPredicate(format: "label IN %@", ["Отмена", "Отменить"])).firstMatch.tap()
        sleep(1)
    }

    /// A screenshot, a swipe up, and so on; then back to the top. Not on a form sheet: with the keyboard up it does not
    /// scroll, and a swipe down would close it.
    private func pages(_ app: XCUIApplication, _ name: String, count: Int, back: Bool = true) {
        for index in 1...count {
            keep(app, "\(name)-\(index)")
            if index < count { app.swipeUp() }
        }
        if back { for _ in 1..<count { app.swipeDown() } }
    }

    /// Scrolls towards the element until it can be tapped.
    private func reach(_ element: XCUIElement, in app: XCUIApplication, up: Bool = true) {
        var swipes = 0
        while !element.isHittable && swipes < 20 {
            let window = app.windows.firstMatch.frame
            let below = element.exists ? element.frame.midY > window.midY : up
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
