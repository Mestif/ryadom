import XCTest

/// The ring on the card: each category in its colour from «Расходы по категориям», on every card colour,
/// in both designs and themes; at AX sizes «Сегодня» drops the small ring and «Финансы» keeps a readable one.
final class CategoryRingUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    func testRingInEveryDesignColourAndTheme() {
        for design in ["confident", "calmBank"] {
            for (theme, colour) in [("original", "theme"), ("original", "mint"), ("midnight", "peach"), ("coast", "graphite"), ("original", "lavender")] {
                let app = launch(["-ryadom.design", design, "-ryadom.theme", theme, "-ryadom.financeCardTint.\(design)", colour])
                let ring = app.descendants(matching: .any)["today-chart-donut"].firstMatch
                XCTAssertTrue(ring.waitForExistence(timeout: UIWait.launch), "\(design) \(theme) \(colour)")
                keep(app, "ring-today-\(design)-\(theme)-\(colour)")
                app.terminate()
            }
        }
    }

    func testRingAtLargestText() {
        for design in ["confident", "calmBank"] {
            let app = launch(["-ryadom.design", design, "-ryadom.theme", "midnight",
                              "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"])
            app.tabBars.buttons.element(boundBy: 1).tap()
            XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "Продукты")).firstMatch.waitForExistence(timeout: UIWait.launch))
            keep(app, "ring-finance-\(design)-ax5")
            app.terminate()
        }
    }

    private func launch(_ extra: [String]) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-ryadom-ui-testing", "-ryadom-ui-sample", "-AppleLanguages", "(ru)",
                               "-ryadom.financeCardLayout", "donut"] + extra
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
