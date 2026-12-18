import XCTest

/// Checks on a copy of a real family journal, which never goes into the repository. Skipped unless the runner gets
/// the path: `TEST_RUNNER_RYADOM_JOURNAL=/path/family-journal.json xcodebuild test … -only-testing:RyadomUITests/OwnerJournalUITests`.
/// The app reads the copy into its own temporary journal (`-ryadom-ui-journal`), so the copy is never changed.
final class OwnerJournalUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
        guard ProcessInfo.processInfo.environment["RYADOM_JOURNAL"] != nil else {
            throw XCTSkip("No journal copy given")
        }
    }

    private func launch() -> XCUIApplication {
        let app = XCUIApplication()
        let path = ProcessInfo.processInfo.environment["RYADOM_JOURNAL"] ?? ""
        // `synthetic` runs the same steps on the generated long history, for comparison.
        let journal = path == "synthetic" ? ["-ryadom-ui-sample", "-ryadom-ui-long-history"] : ["-ryadom-ui-journal", path]
        app.launchArguments = ["-ryadom-ui-testing", "-AppleLanguages", "(ru)"] + journal
        app.launch()
        return app
    }

    /// «Вся история» → a category → down the history → back up to the card, as on the owner's phone.
    func testAllHistoryThenCategoryScrollsBackUp() {
        let app = launch()
        app.tabBars.buttons.element(boundBy: 1).tap()
        let period = app.staticTexts["expense-period-date"]
        XCTAssertTrue(period.waitForExistence(timeout: UIWait.launch))
        let filters = app.buttons["operation-filters"]

        timed("reveal filters") { reveal(filters, in: app) }
        filters.tap()
        timed("all history") {
            app.buttons["Вся история"].tap()
            XCTAssertTrue(count(in: app).waitForExistence(timeout: UIWait.launch))
        }
        let all = count(in: app).label
        keep(app, "1-all-history")

        // A category from the filter menu: the period may have no spending of its own.
        filters.tap()
        let categoryMenu = app.buttons["Категория"]
        if categoryMenu.waitForExistence(timeout: 2) { categoryMenu.tap() }
        let name = ProcessInfo.processInfo.environment["RYADOM_JOURNAL"] == "synthetic" ? "Дом" : "Продукты"
        let choice = app.buttons.matching(NSPredicate(format: "label == %@", name)).firstMatch
        XCTAssertTrue(choice.waitForExistence(timeout: 5))
        timed("pick category") {
            choice.tap()
            XCTAssertTrue(filters.waitForExistence(timeout: UIWait.launch))
        }
        XCTAssertNotEqual(count(in: app).label, all)
        keep(app, "2-category")

        for index in 1...6 {
            timed("swipe down the history \(index)") { app.swipeUp() }
        }
        keep(app, "3-deep")
        timed("back up to the card") { reveal(period, in: app, scrollingUp: true, attempts: 20) }
        keep(app, "4-back-up")

        // The same from the category rows of the card, when the period has them.
        let row = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "operation-summary-")).firstMatch
        if row.exists {
            timed("reveal a category row") { reveal(row, in: app) }
            timed("tap the row") { row.tap() }
            for _ in 1...6 { app.swipeUp() }
            timed("back up again") { reveal(period, in: app, scrollingUp: true, attempts: 20) }
            keep(app, "5-row-back-up")
        }
    }

    // MARK: Helpers

    private func count(in app: XCUIApplication) -> XCUIElement {
        app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", "Операций ·")).firstMatch
    }

    private func timed(_ step: String, _ work: () -> Void) {
        let start = Date()
        work()
        let seconds = Date().timeIntervalSince(start)
        let attachment = XCTAttachment(string: String(format: "%@: %.2f s", step, seconds))
        attachment.name = "time \(step)"
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    private func reveal(_ element: XCUIElement, in app: XCUIApplication, scrollingUp: Bool = false, attempts: Int = 8) {
        var swipes = 0
        for _ in 0..<attempts where !element.isHittable {
            if scrollingUp { app.swipeDown() } else { app.swipeUp() }
            swipes += 1
        }
        let note = XCTAttachment(string: "swipes to \(element.identifier): \(swipes)")
        note.name = "swipes"
        note.lifetime = .keepAlways
        add(note)
        XCTAssertTrue(element.isHittable, "Could not scroll to \(element)")
    }

    private func keep(_ app: XCUIApplication, _ name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
