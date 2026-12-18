import XCTest

/// Switches the finance card through every layout and keeps a screenshot of each for review.
final class FinanceCardLayoutUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    func testEveryLayoutCanBeChosenInSettings() {
        let app = XCUIApplication()
        app.launchArguments = ["-ryadom-ui-testing", "-ryadom-ui-sample"]
        app.launch()

        // The layout choices affect «Финансы»; «Сегодня» keeps the basic monthly card.
        app.tabBars.buttons.element(boundBy: 1).tap()
        for layout in ["donut", "ranking", "daily", "summary"] {
            let choice = app.buttons["finance-layout-\(layout)"]
            openAppearance(app, scrollingTo: choice)
            if layout == "donut" { keep(app, "0-appearance") }
            choice.tap()
            XCTAssertTrue(choice.isSelected)
            closeAppearance(app)
            XCTAssertTrue(app.buttons["quick-expense"].firstMatch.waitForExistence(timeout: 5))
            keep(app, "finance-\(layout)")
            if layout == "donut" {
                app.tabBars.buttons.element(boundBy: 0).tap()
                let month = app.buttons["today-money"]
                XCTAssertTrue(month.waitForExistence(timeout: 5))
                XCTAssertTrue(app.buttons["edit-budget"].exists)
                XCTAssertFalse(app.buttons["expense-period-next"].exists)
                app.tabBars.buttons.element(boundBy: 1).tap()
            }
        }

        XCTAssertFalse(app.buttons["open-inbox"].exists, "Payments to review are shown on «Сегодня» only")
        keep(app, "finance-top")
        app.swipeUp()
        XCTAssertTrue(app.tabBars.buttons.element(boundBy: 0).isHittable, "The tab bar stays whole after scrolling")
        keep(app, "finance-scrolled")
    }

    /// Opens Settings → «Внешний вид» and scrolls to `choice`.
    private func openAppearance(_ app: XCUIApplication, scrollingTo choice: XCUIElement) {
        app.buttons["open-settings"].tap()
        let link = app.buttons["open-appearance"]
        XCTAssertTrue(link.waitForExistence(timeout: 5))
        var swipes = 0
        while !link.isHittable && swipes < 8 {
            app.swipeUp()
            swipes += 1
        }
        link.tap()
        XCTAssertTrue(app.buttons["design-confident"].waitForExistence(timeout: 5))
        swipes = 0
        while !choice.isHittable && swipes < 6 {
            app.swipeUp()
            swipes += 1
        }
        XCTAssertTrue(choice.isHittable)
    }

    private func closeAppearance(_ app: XCUIApplication) {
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
