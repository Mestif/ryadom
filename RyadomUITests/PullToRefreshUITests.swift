import XCTest

/// «Потянуть вниз — обновить» on every tab and in every design. UI tests have no real family folder:
/// without one the gesture just refreshes; `-ryadom-ui-conflicts` gives a folder that cannot be reached,
/// so the pages must show a quiet line and no alert.
final class PullToRefreshUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    func testWithoutAFolderNothingIsReported() {
        let app = launch(design: "confident", folder: false)
        for tab in 0..<4 {
            open(tab, in: app)
            pull(app)
            XCTAssertFalse(app.descendants(matching: .any)["sync-refresh-problem"].firstMatch.waitForExistence(timeout: 2), "tab \(tab)")
            XCTAssertEqual(app.alerts.count, 0)
        }
    }

    func testUnreachableFolderShowsAQuietLineInEveryDesign() {
        // Each design starts on another tab, so every tab's own gesture is checked on a fresh launch;
        // after that the line stays on the other pages until an exchange works.
        for (index, design) in ["confident", "calmBank"].enumerated() {
            let app = launch(design: design, folder: true)
            for tab in (0..<4).map({ ($0 + index) % 4 }) {
                open(tab, in: app)
                pull(app)
                let note = app.descendants(matching: .any)["sync-refresh-problem"].firstMatch
                XCTAssertTrue(note.waitForExistence(timeout: UIWait.launch), "\(design), tab \(tab)")
                XCTAssertTrue(note.label.contains("Обмен с папкой"), note.label)
                XCTAssertEqual(app.alerts.count, 0)
                keep(app, "\(design)-tab\(tab)")
            }
            app.terminate()
        }
    }

    private func launch(design: String, folder: Bool) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-ryadom-ui-testing", "-ryadom-ui-sample", "-AppleLanguages", "(ru)", "-ryadom.design", design]
            + (folder ? ["-ryadom-ui-conflicts"] : [])
        app.launch()
        XCTAssertTrue(app.tabBars.firstMatch.waitForExistence(timeout: UIWait.launch))
        return app
    }

    private func open(_ tab: Int, in app: XCUIApplication) {
        app.tabBars.buttons.element(boundBy: tab).tap()
        sleep(1)
    }

    /// A slow drag from the top of the page, like a thumb pulling the list down.
    private func pull(_ app: XCUIApplication) {
        let start = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.45))
        let end = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.95))
        start.press(forDuration: 0.1, thenDragTo: end, withVelocity: .slow, thenHoldForDuration: 0.3)
    }

    private func keep(_ app: XCUIApplication, _ name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
