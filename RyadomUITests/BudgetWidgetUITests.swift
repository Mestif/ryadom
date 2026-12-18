import XCTest

final class BudgetWidgetUITests: XCTestCase {
    func testExpenseLinkOpensTheEditorOnColdAndWarmLaunch() {
        let app = XCUIApplication()
        app.launchArguments = ["-ryadom-ui-testing", "-AppleLanguages", "(ru)"]
        let url = URL(string: "ryadom://expense")!
        if app.state != .notRunning { app.terminate() }
        app.open(url)
        XCTAssertTrue(app.textFields["entry-amount"].waitForExistence(timeout: 5))

        app.buttons["Отмена"].tap()
        XCUIDevice.shared.system.open(url)
        XCTAssertTrue(app.textFields["entry-amount"].waitForExistence(timeout: 5))
    }
}
