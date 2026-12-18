import XCTest

/// «Платежи на проверку» on «Сегодня»: one look in both designs, card colours and themes, at AX5 and in ru/en/es.
final class InboxBannerUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    func testSameRowInEveryDesignColourAndTheme() {
        var heights: [CGFloat] = []
        for design in ["confident", "calmBank"] {
            for (theme, colour) in [("original", "theme"), ("original", "peach"), ("midnight", "theme"), ("coast", "graphite")] {
                let app = launch(["-ryadom.design", design, "-ryadom.theme", theme, "-ryadom.financeCardTint.\(design)", colour])
                let row = app.buttons["open-inbox"]
                XCTAssertTrue(row.waitForExistence(timeout: UIWait.launch), "\(design) \(theme)")
                XCTAssertEqual(row.label, "Платежи на проверку: 2", "The count is read out with the name")
                heights.append(row.frame.height)
                keep(row, "inbox-\(design)-\(theme)-\(colour)")
                app.terminate()
            }
        }
        // The same row in both designs: one height everywhere.
        XCTAssertLessThan((heights.max() ?? 0) - (heights.min() ?? 0), 2, "\(heights)")
    }

    func testLargestTextAndLanguages() {
        for design in ["confident", "calmBank"] {
            let app = launch(["-ryadom.design", design, "-ryadom.theme", "midnight",
                              "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"])
            let row = app.buttons["open-inbox"]
            XCTAssertTrue(row.waitForExistence(timeout: UIWait.launch))
            for _ in 0..<6 where !row.isHittable { app.swipeUp() }
            XCTAssertTrue(row.isHittable)
            XCTAssertLessThanOrEqual(row.frame.maxX, app.windows.firstMatch.frame.maxX + 1, "Nothing runs off the screen")
            keep(row, "inbox-\(design)-ax5")
            row.tap()
            XCTAssertTrue(app.navigationBars.firstMatch.waitForExistence(timeout: 5), "The row opens the inbox")
            app.terminate()
        }
        for (language, title) in [("en", "Payments to review: 2"), ("es", "Pagos por revisar: 2")] {
            let app = launch(["-AppleLanguages", "(\(language))"], language: false)
            let row = app.buttons["open-inbox"]
            XCTAssertTrue(row.waitForExistence(timeout: UIWait.launch), language)
            keep(row, "inbox-\(language)")
            XCTAssertEqual(row.label, title, language)
            app.terminate()
        }
    }

    private func launch(_ extra: [String], language: Bool = true) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-ryadom-ui-testing", "-ryadom-ui-sample"] + (language ? ["-AppleLanguages", "(ru)"] : []) + extra
        app.launch()
        return app
    }

    private func keep(_ element: XCUIElement, _ name: String) {
        let attachment = XCTAttachment(screenshot: element.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
