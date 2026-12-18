import XCTest

/// Settings → «Экспорт CSV»: the period changes the file, and the file can be saved or sent.
final class OperationExportUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    func testExportPageOffersPeriodsAndTheFile() {
        let app = XCUIApplication()
        app.launchArguments = ["-ryadom-ui-testing", "-ryadom-ui-sample"]
        app.launch()

        app.buttons["open-settings"].tap()
        let row = app.buttons["open-operation-export"]
        XCTAssertTrue(row.waitForExistence(timeout: 5))
        var swipes = 0
        while !row.isHittable && swipes < 6 {
            app.swipeUp()
            swipes += 1
        }
        row.tap()

        let save = app.buttons["export-save"]
        XCTAssertTrue(save.waitForExistence(timeout: 5))
        XCTAssertTrue(save.isEnabled, "The sample month has operations")
        XCTAssertTrue(app.buttons["export-share"].exists)
        XCTAssertTrue(fileName(containing: ".csv", in: app).exists)
        keep(app, "1-month")

        app.buttons["Вся история"].tap()
        XCTAssertTrue(fileName(containing: "вся-история", in: app).waitForExistence(timeout: 5))

        app.buttons["Свой период"].tap()
        XCTAssertTrue(app.datePickers["export-from"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.datePickers["export-to"].exists)
        XCTAssertTrue(fileName(containing: "–", in: app).waitForExistence(timeout: 5))
        keep(app, "2-custom")

        save.tap()
        // The system save sheet opens over the page; closing it leaves the page as it was.
        let cancel = app.buttons.matching(NSPredicate(format: "label IN %@", ["Отменить", "Отмена", "Cancel"])).firstMatch
        XCTAssertTrue(cancel.waitForExistence(timeout: UIWait.launch), "The save sheet opens")
        keep(app, "3-save")
        cancel.tap()
        XCTAssertTrue(save.waitForExistence(timeout: 5))
        XCTAssertFalse(app.staticTexts["Не удалось сохранить файл"].exists)
    }

    private func fileName(containing text: String, in app: XCUIApplication) -> XCUIElement {
        app.staticTexts.containing(NSPredicate(format: "label CONTAINS %@", text)).firstMatch
    }

    private func keep(_ app: XCUIApplication, _ name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
