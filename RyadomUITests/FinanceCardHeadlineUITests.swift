import XCTest

/// «Настройки → Внешний вид → Настроить карточку → Главное число» on «Сегодня», on «Финансах» and on every card layout.
final class FinanceCardHeadlineUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    func testChoiceInSettingsChangesBothCards() {
        let app = XCUIApplication()
        app.launchArguments = ["-ryadom-ui-testing", "-ryadom-ui-sample", "-AppleLanguages", "(ru)"]
        app.launch()
        let remainder = app.descendants(matching: .any)["finance-budget-remainder"].firstMatch
        let spent = app.descendants(matching: .any)["finance-spent-headline"].firstMatch
        XCTAssertTrue(remainder.waitForExistence(timeout: 5), "«Авто» with a budget: «Осталось»")

        openAppearance(app, scrollingTo: app.buttons["finance-headline-spent"])
        XCTAssertTrue(app.buttons["finance-headline-automatic"].isSelected)
        XCTAssertFalse(app.buttons["finance-headline-balance"].exists, "«Баланс» needs «Учитывать доходы»")
        app.buttons["finance-headline-spent"].tap()
        XCTAssertTrue(app.buttons["finance-headline-spent"].isSelected)
        keep(app, "appearance-headline")
        closeAppearance(app)

        XCTAssertTrue(spent.waitForExistence(timeout: 5))
        XCTAssertTrue(spent.label.contains("Потрачено"))
        XCTAssertFalse(remainder.exists)
        XCTAssertTrue(app.buttons["edit-budget"].exists, "The budget stays on the card, smaller")
        keep(app, "today-spent")
        app.tabBars.buttons.element(boundBy: 1).tap()
        XCTAssertTrue(app.buttons["expense-period-next"].waitForExistence(timeout: 5))
        XCTAssertTrue(spent.exists)
        XCTAssertFalse(remainder.exists)

        // Back to «Авто», so other tests on this simulator see the card as it was.
        openAppearance(app, scrollingTo: app.buttons["finance-headline-automatic"])
        app.buttons["finance-headline-automatic"].tap()
        XCTAssertTrue(app.buttons["finance-headline-automatic"].isSelected)
        closeAppearance(app)
        XCTAssertTrue(remainder.waitForExistence(timeout: 5))
        XCTAssertFalse(spent.exists)
    }

    /// Launch arguments set the choice for one launch only and leave the simulator's settings alone.
    func testEveryLayoutAndDesignPutsTheChoiceFirst() {
        let designs = ["confident", "calmBank"]
        for (index, layout) in ["summary", "donut", "ranking", "daily"].enumerated() {
            for headline in ["remaining", "spent", "balance"] {
                let app = XCUIApplication()
                app.launchArguments = [
                    "-ryadom-ui-testing", "-ryadom-ui-sample", "-AppleLanguages", "(ru)",
                    "-ryadom.financeCardLayout", layout, "-ryadom.design", designs[index % designs.count],
                    "-ryadom.financeCardHeadline", headline,
                ]
                app.launch()
                app.tabBars.buttons.element(boundBy: 1).tap()
                XCTAssertTrue(app.buttons["expense-period-next"].waitForExistence(timeout: 5))
                let remainder = app.descendants(matching: .any)["finance-budget-remainder"].firstMatch
                let spent = app.descendants(matching: .any)["finance-spent-headline"].firstMatch
                let balance = app.descendants(matching: .any)["finance-balance-headline"].firstMatch
                let context = "\(layout), \(headline)"
                switch headline {
                case "remaining":
                    XCTAssertTrue(remainder.exists, context)
                    XCTAssertFalse(spent.exists, context)
                    // Spending stays on the card: in the budget row, or in the middle of the donut.
                    XCTAssertTrue(app.staticTexts["Потрачено"].firstMatch.exists, context)
                case "spent":
                    XCTAssertFalse(remainder.exists, context)
                    // The donut has «Потрачено» in its middle instead.
                    XCTAssertEqual(spent.exists, layout != "donut", context)
                default:
                    // Income is off in the sample: a saved «Баланс» acts as «Авто».
                    XCTAssertFalse(balance.exists, context)
                    XCTAssertEqual(remainder.exists, layout == "summary", context)
                }
                XCTAssertTrue(app.buttons["edit-budget"].exists, context)
                keep(app, "finance-\(layout)-\(designs[index % designs.count])-\(headline)")
                app.terminate()
            }
        }
    }

    private func openAppearance(_ app: XCUIApplication, scrollingTo choice: XCUIElement) {
        app.buttons["open-settings"].tap()
        let link = app.buttons["open-appearance"]
        XCTAssertTrue(link.waitForExistence(timeout: 5))
        for _ in 0..<8 where !link.isHittable { app.swipeUp() }
        link.tap()
        let setup = app.buttons["open-finance-card-setup"]
        XCTAssertTrue(setup.waitForExistence(timeout: 5))
        for _ in 0..<6 where !setup.isHittable { app.swipeUp() }
        setup.tap()
        XCTAssertTrue(choice.waitForExistence(timeout: 5))
        for _ in 0..<6 where !choice.isHittable { app.swipeUp() }
        XCTAssertTrue(choice.isHittable)
    }

    private func closeAppearance(_ app: XCUIApplication) {
        app.navigationBars.buttons.element(boundBy: 0).tap()
        app.navigationBars.buttons.element(boundBy: 0).tap()
        app.buttons["close-settings"].tap()
    }

    private func keep(_ app: XCUIApplication, _ name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
