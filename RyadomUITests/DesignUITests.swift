import XCTest

/// Switches between «Уверенный» and «Спокойный», picks a card colour in each and keeps screenshots.
final class DesignUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    func testEveryDesignCanBeChosenInSettings() {
        let app = XCUIApplication()
        app.launchArguments = ["-ryadom-ui-testing", "-ryadom-ui-sample"]
        app.launch()

        // Ends on «Уверенный», the default, so later runs start from it.
        for design in ["calmBank", "confident"] {
            let choice = app.buttons["design-\(design)"]
            openAppearance(app, scrollingTo: choice)
            choice.tap()
            XCTAssertTrue(choice.isSelected)
            if design == "confident" { keep(app, "0-appearance") }
            closeAppearance(app)

            XCTAssertTrue(app.buttons["quick-expense"].firstMatch.waitForExistence(timeout: 5))
            XCTAssertTrue(app.buttons["open-inbox"].exists)
            keep(app, "\(design)-today")
            app.tabBars.buttons.element(boundBy: 1).tap()
            XCTAssertTrue(app.buttons["quick-expense"].firstMatch.waitForExistence(timeout: 5))
            keep(app, "\(design)-finance")
            app.tabBars.buttons.element(boundBy: 3).tap()
            XCTAssertTrue(app.buttons["select-shopping-list"].waitForExistence(timeout: 5))
            keep(app, "\(design)-lists")
            app.tabBars.buttons.element(boundBy: 0).tap()
        }
    }

    /// Each design keeps its own colour; the simulator's setting goes back to «Как в теме» at the end.
    func testCardColourIsChosenForEachDesign() {
        let app = XCUIApplication()
        app.launchArguments = ["-ryadom-ui-testing", "-ryadom-ui-sample", "-AppleLanguages", "(ru)"]
        app.launch()

        for (design, colour) in [("calmBank", "peach"), ("confident", "sky")] {
            let choice = app.buttons["design-\(design)"]
            openAppearance(app, scrollingTo: choice)
            choice.tap()
            let tint = app.buttons["finance-card-tint-\(colour)"]
            for _ in 0..<8 where !tint.isHittable { app.swipeUp() }
            XCTAssertTrue(app.buttons["finance-card-tint-theme"].isSelected, "\(design) starts with the theme's colour")
            tint.tap()
            XCTAssertTrue(tint.isSelected)
            keep(app, "\(design)-\(colour)-appearance")
            closeAppearance(app)
            XCTAssertTrue(app.buttons["quick-expense"].firstMatch.waitForExistence(timeout: 5))
            keep(app, "\(design)-\(colour)-today")
        }

        // Back on «Спокойный» its own colour is still chosen; then both go back to the default.
        for (design, colour) in [("calmBank", "peach"), ("confident", "sky")] {
            let choice = app.buttons["design-\(design)"]
            openAppearance(app, scrollingTo: choice)
            choice.tap()
            let tint = app.buttons["finance-card-tint-\(colour)"]
            for _ in 0..<8 where !tint.isHittable { app.swipeUp() }
            XCTAssertTrue(tint.isSelected, "\(design) keeps \(colour)")
            app.buttons["finance-card-tint-theme"].tap()
            closeAppearance(app)
        }
    }

    /// Every colour in both designs, on the light «Тёплая» and the dark «Полночь» theme.
    func testEveryCardColourInBothDesignsAndThemes() {
        for design in ["confident", "calmBank"] {
            for theme in ["original", "midnight"] {
                for colour in ["theme", "mint", "sky", "peach", "lavender", "graphite"] {
                    let app = XCUIApplication()
                    app.launchArguments = ["-ryadom-ui-testing", "-ryadom-ui-sample", "-ryadom-ui-income", "-AppleLanguages", "(ru)",
                                           "-ryadom.design", design, "-ryadom.theme", theme,
                                           "-ryadom.financeCardTint.\(design)", colour]
                    app.launch()
                    XCTAssertTrue(app.buttons["quick-income"].waitForExistence(timeout: UIWait.launch), "\(design) \(theme) \(colour)")
                    keep(app, "tint-\(design)-\(theme)-\(colour)")
                    app.terminate()
                }
            }
        }
        let large = XCUIApplication()
        large.launchArguments = ["-ryadom-ui-testing", "-ryadom-ui-sample", "-AppleLanguages", "(ru)",
                                 "-ryadom.design", "calmBank", "-ryadom.financeCardTint.calmBank", "lavender",
                                 "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]
        large.launch()
        XCTAssertTrue(large.buttons["quick-expense"].waitForExistence(timeout: UIWait.launch))
        keep(large, "tint-calmBank-lavender-ax5")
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
