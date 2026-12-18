import XCTest

/// п.7 «Отчёты» with `-ryadom-ui-reports`: fourteen months of spending, a salary every month and a transfer.
/// This month against the last: groceries 120,00 against 100,00, transport 45,00 against 60,00, health new at 30,00,
/// home gone from 80,00 — 195,00 against 240,00 in all.
final class ReportsUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    private var thisMonth: String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "ru")
        formatter.dateFormat = "LLLL"
        let name = formatter.string(from: .now)
        return name.prefix(1).uppercased() + name.dropFirst()
    }

    private func openReports(_ extra: [String] = []) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-ryadom-ui-testing", "-ryadom-ui-reports", "-AppleLanguages", "(ru)"] + extra
        app.launch()
        app.tabBars.buttons.element(boundBy: 1).tap()
        let link = app.buttons["open-reports"]
        XCTAssertTrue(link.waitForExistence(timeout: 5))
        reach(link, in: app)
        link.tap()
        XCTAssertTrue(app.staticTexts["report-year"].waitForExistence(timeout: 5))
        return app
    }

    func testYearOpensTheMonth() {
        let app = openReports()
        let year = Calendar(identifier: .gregorian).component(.year, from: .now)
        XCTAssertEqual(app.staticTexts["report-year"].label, String(year))
        XCTAssertTrue(app.descendants(matching: .any)["report-chart"].exists)
        XCTAssertFalse(app.descendants(matching: .any)["report-year-income"].exists, "Income only with «Учитывать доходы»")
        keep(app, "1-year")

        let month = app.buttons.matching(identifier: "report-month").matching(NSPredicate(format: "label BEGINSWITH %@", thisMonth)).firstMatch
        reach(month, in: app)
        XCTAssertTrue(month.label.contains("195,00"), month.label)
        month.tap()
        let operations = app.buttons.matching(identifier: "report-operation")
        XCTAssertTrue(operations.firstMatch.waitForExistence(timeout: 5))
        XCTAssertEqual(operations.count, 3, "Three expenses; the salary and the transfer are not spending")
        XCTAssertTrue(app.descendants(matching: .any)["report-history-summary"].label.contains("195,00"))
        keep(app, "2-month-history")
        operations.firstMatch.tap()
        XCTAssertTrue(app.buttons["Отмена"].waitForExistence(timeout: 5), "An operation opens its editor")
        app.buttons["Отмена"].tap()
        app.navigationBars.buttons.element(boundBy: 0).tap()

        // Years go back to the first entry and not past this one.
        let previous = app.buttons["report-year-previous"]
        reach(previous, in: app, up: false)
        XCTAssertFalse(app.buttons["report-year-next"].isEnabled)
        previous.tap()
        XCTAssertEqual(app.staticTexts["report-year"].label, String(year - 1))
        XCTAssertTrue(app.buttons["report-year-next"].isEnabled)
        app.buttons["close-reports"].tap()
        XCTAssertTrue(app.buttons["open-reports"].waitForExistence(timeout: 5))
    }

    func testComparisonHighlightsGrowthAndOpensTheCategory() {
        let app = openReports()
        let spent = app.descendants(matching: .any)["report-compare-spent"]
        reach(spent, in: app)
        XCTAssertTrue(spent.label.contains("195,00"), spent.label)
        XCTAssertTrue(spent.label.contains("240,00"))
        XCTAssertTrue(spent.label.contains("Меньше на 45,00"), spent.label)
        XCTAssertTrue(app.staticTexts["report-compared-month"].label.contains("против"))

        let groceries = app.buttons["report-category-groceries"]
        reach(groceries, in: app)
        XCTAssertTrue(groceries.label.contains("Больше на 20,00"), groceries.label)
        XCTAssertTrue(groceries.label.contains("20"))
        XCTAssertTrue(app.buttons["report-category-health"].label.contains("Новая трата"))
        XCTAssertTrue(app.buttons["report-category-home"].label.contains("Меньше на 80,00"))
        keep(app, "3-comparison")
        groceries.tap()
        let operations = app.buttons.matching(identifier: "report-operation")
        XCTAssertTrue(operations.firstMatch.waitForExistence(timeout: 5))
        XCTAssertEqual(operations.count, 1)
        XCTAssertTrue(operations.firstMatch.label.contains("Продукты на неделю"))
        app.navigationBars.buttons.element(boundBy: 0).tap()

        let previous = app.buttons["report-compared-month-previous"]
        reach(previous, in: app)
        XCTAssertFalse(app.buttons["report-compared-month-next"].isEnabled, "No month after this one")
        previous.tap()
        XCTAssertTrue(app.buttons["report-compared-month-next"].isEnabled)
        XCTAssertTrue(app.descendants(matching: .any)["report-compare-spent"].label.contains("240,00"))
    }

    func testIncomeIsCountedWhenTheFamilyCountsIt() {
        let app = openReports(["-ryadom-ui-income"])
        let income = app.descendants(matching: .any)["report-year-income"]
        XCTAssertTrue(income.waitForExistence(timeout: 5))
        XCTAssertTrue(app.descendants(matching: .any)["report-year-balance"].exists)
        keep(app, "4-income")
        let month = app.buttons.matching(identifier: "report-month").matching(NSPredicate(format: "label BEGINSWITH %@", thisMonth)).firstMatch
        reach(month, in: app)
        XCTAssertTrue(month.label.contains("доходы 1") && month.label.contains("500,00"), month.label)
        month.tap()
        XCTAssertTrue(app.buttons.matching(identifier: "report-operation").firstMatch.waitForExistence(timeout: 5))
        XCTAssertEqual(app.buttons.matching(identifier: "report-operation").count, 4, "Three expenses and the salary, no transfer")
        app.navigationBars.buttons.element(boundBy: 0).tap()
        let compare = app.descendants(matching: .any)["report-compare-income"]
        reach(compare, in: app)
        XCTAssertTrue(compare.label.contains("Без изменений"))
    }

    func testChartSpeaksEveryMonth() {
        let app = openReports()
        let chart = app.descendants(matching: .any)["report-chart"]
        XCTAssertTrue(chart.exists)
        let bar = app.descendants(matching: .any).matching(NSPredicate(format: "label == %@", thisMonth)).firstMatch
        XCTAssertTrue(bar.exists, "Every bar has a month and an amount for VoiceOver")
        let value = bar.value as? String ?? ""
        XCTAssertTrue(value.contains("195,00") && value.contains("месяц ещё идёт"), value)
        // The priciest month says so, and the average line is read out too.
        let priciest = app.descendants(matching: .any).matching(NSPredicate(format: "value CONTAINS %@", "самый затратный")).firstMatch
        XCTAssertTrue(priciest.exists, "One bar is the priciest month")
        XCTAssertTrue(app.descendants(matching: .any).matching(NSPredicate(format: "label == %@", "В среднем за месяц")).firstMatch.exists)
    }

    /// A tap on a bar opens that month, as its row in the list does.
    func testTappingABarOpensItsMonth() {
        let app = openReports()
        let bar = app.descendants(matching: .any).matching(NSPredicate(format: "label == %@", thisMonth)).firstMatch
        XCTAssertTrue(bar.waitForExistence(timeout: 5))
        keep(app, "7-year-chart")
        bar.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.7)).tap()
        XCTAssertTrue(app.buttons.matching(identifier: "report-operation").firstMatch.waitForExistence(timeout: 5), "The month opens")
        XCTAssertEqual(app.buttons.matching(identifier: "report-operation").count, 3, "This month: three expenses")
    }

    /// The list stays, compact, with the change against the same month last year where there was one.
    func testMonthListComparesWithLastYear() {
        let app = openReports()
        let change = app.descendants(matching: .any)["report-month-change"].firstMatch
        let months = app.buttons.matching(identifier: "report-month")
        reach(months.firstMatch, in: app)
        XCTAssertGreaterThan(months.count, 0)
        let compared = months.matching(NSPredicate(format: "label CONTAINS %@", "прошлого года на")).firstMatch
        XCTAssertTrue(compared.exists, "A month with last year's spending shows the change")
        XCTAssertLessThan(months.firstMatch.frame.height, 56, "Compact rows")
        _ = change
        keep(app, "8-month-list")
    }

    func testEveryDesign() {
        for design in ["confident", "calmBank"] {
            let app = openReports(["-ryadom.design", design, "-ryadom-ui-income"])
            keep(app, "5-design-\(design)-1")
            reach(app.buttons["report-category-groceries"], in: app)
            keep(app, "5-design-\(design)-2")
            app.terminate()
        }
    }

    func testLargestTextInTheDarkTheme() {
        let app = openReports(["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL",
                               "-ryadom.theme", "midnight", "-ryadom-ui-income"])
        keep(app, "6-large-1")
        for index in 2...6 {
            app.swipeUp()
            keep(app, "6-large-\(index)")
        }
        let groceries = app.buttons["report-category-groceries"]
        reach(groceries, in: app)
        groceries.tap()
        XCTAssertTrue(app.buttons.matching(identifier: "report-operation").firstMatch.waitForExistence(timeout: 5))
        keep(app, "6-large-history")
    }

    // MARK: Helpers

    /// Scrolls towards the element until it can be tapped, with short drags that do not jump over it.
    private func reach(_ element: XCUIElement, in app: XCUIApplication, up: Bool = true) {
        var drags = 0
        while !element.isHittable && drags < 24 {
            let window = app.windows.firstMatch
            let below = element.exists ? element.frame.midY > window.frame.midY : up
            let top = window.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.3))
            let middle = window.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.6))
            if below {
                middle.press(forDuration: 0.05, thenDragTo: top, withVelocity: .slow, thenHoldForDuration: 0.3)
            } else {
                top.press(forDuration: 0.05, thenDragTo: middle, withVelocity: .slow, thenHoldForDuration: 0.3)
            }
            drags += 1
        }
        XCTAssertTrue(element.isHittable, "\(element) is reachable")
    }

    private func keep(_ app: XCUIApplication, _ name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
