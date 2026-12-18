import XCTest

final class FamilySyncSettingsUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    func testEqualButtonsAndCollapsedGuideInBothDesignsAndThemes() {
        for design in ["confident", "calmBank"] {
            for theme in ["original", "midnight"] {
                let app = openSettings(language: "ru", design: design, theme: theme)
                let create = app.buttons["create-family-folder"]
                let join = app.buttons["join-family-folder"]
                let guide = app.buttons["Как это работает"]
                XCTAssertTrue(guide.waitForExistence(timeout: 5))
                XCTAssertTrue(create.isHittable)
                XCTAssertTrue(join.isHittable)
                XCTAssertEqual(create.frame.width, join.frame.width, accuracy: 1)
                XCTAssertEqual(create.frame.height, join.frame.height, accuracy: 1)
                XCTAssertEqual(create.frame.midY, join.frame.midY, accuracy: 1)
                XCTAssertLessThan(create.frame.maxX, join.frame.minX)
                XCTAssertGreaterThanOrEqual(create.frame.height, 44)
                let summary = app.staticTexts["Семейный журнал хранится в общей папке iCloud Drive."]
                XCTAssertTrue(summary.exists)
                XCTAssertGreaterThan(summary.frame.minY, create.frame.maxY)
                XCTAssertLessThan(summary.frame.maxY, guide.frame.minY)
                keep(app, "icloud-\(design)-\(theme)")

                if design == "confident" && theme == "original" {
                    XCTAssertTrue(app.buttons["Проверить настройки iCloud"].waitForExistence(timeout: 5))
                    let createHelp = instructions(in: app, startingWith: "Для создания папки")
                    let joinHelp = instructions(in: app, startingWith: "Если вас пригласили")
                    XCTAssertFalse(createHelp.exists)
                    XCTAssertFalse(joinHelp.exists)
                    guide.tap()
                    XCTAssertTrue(createHelp.waitForExistence(timeout: 5))
                    XCTAssertTrue(joinHelp.exists)
                    keep(app, "icloud-guide")
                    guide.tap()
                    XCTAssertTrue(joinHelp.waitForNonExistence(timeout: 5))
                }
                app.terminate()
            }
        }
    }

    func testLargestTextAndLocalizedGuide() {
        let languages = [
            ("ru", "Создать семейную папку", "Присоединиться к семье", "Как это работает", "Если вас пригласили"),
            ("en", "Create a family folder", "Join family", "How it works", "If you were invited"),
            ("es", "Crear una carpeta familiar", "Unirte a la familia", "Cómo funciona", "Si te han invitado")
        ]
        for (language, createTitle, joinTitle, guideTitle, joinHelp) in languages {
            let app = openSettings(language: language, design: language == "en" ? "confident" : "calmBank",
                                   theme: language == "en" ? "original" : "midnight", largestText: true)
            let create = app.buttons["create-family-folder"]
            let join = app.buttons["join-family-folder"]
            XCTAssertTrue(create.waitForExistence(timeout: 5))
            XCTAssertEqual(create.label, createTitle)
            XCTAssertEqual(join.label, joinTitle)
            XCTAssertEqual(create.frame.width, join.frame.width, accuracy: 1)
            XCTAssertGreaterThan(join.frame.minY, create.frame.maxY)
            XCTAssertLessThan(join.frame.maxX, app.windows.firstMatch.frame.maxX)
            reveal(join, in: app)
            keep(app, "icloud-ax5-\(language)")

            let guide = app.buttons[guideTitle]
            reveal(guide, in: app)
            guide.tap()
            reveal(instructions(in: app, startingWith: joinHelp), in: app)
            app.terminate()
        }
    }

    func testConnectedFolderShowsStatusAndCanBeDisconnected() {
        let app = openSettings(language: "ru", design: "confident", theme: "original",
                               extra: ["-ryadom-ui-conflicts", "-ryadom-ui-sample", "-ryadom-ui-list-news"])
        let folder = app.descendants(matching: .any)["sync-folder-name"].firstMatch
        XCTAssertTrue(folder.waitForExistence(timeout: 5))
        XCTAssertEqual(folder.label, "Ryadom")
        XCTAssertEqual(app.staticTexts["sync-family-members"].label, "Участники журнала: 1")
        XCTAssertTrue(instructions(in: app, startingWith: "Последний обмен:").exists)
        XCTAssertTrue(app.buttons["sync-now"].exists)
        XCTAssertTrue(app.buttons["invite-family"].exists)
        XCTAssertFalse(app.buttons["create-family-folder"].exists)
        XCTAssertFalse(app.buttons["join-family-folder"].exists)
        XCTAssertFalse(app.buttons["Как это работает"].exists)
        keep(app, "icloud-connected")

        let disconnect = app.buttons["disconnect-sync"]
        reveal(disconnect, in: app)
        disconnect.tap()
        XCTAssertTrue(app.buttons["create-family-folder"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["join-family-folder"].exists)
        XCTAssertFalse(folder.exists)
    }

    private func openSettings(language: String, design: String, theme: String,
                              largestText: Bool = false, extra: [String] = []) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-ryadom-ui-testing", "-AppleLanguages", "(\(language))",
                               "-ryadom.design", design, "-ryadom.theme", theme] + extra
        if largestText {
            app.launchArguments += ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]
        }
        app.launch()
        let settings = app.buttons["open-settings"].firstMatch
        XCTAssertTrue(settings.waitForExistence(timeout: UIWait.launch))
        settings.tap()
        return app
    }

    private func instructions(in app: XCUIApplication, startingWith prefix: String) -> XCUIElement {
        app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", prefix)).firstMatch
    }

    private func reveal(_ element: XCUIElement, in app: XCUIApplication) {
        for _ in 0..<6 where !element.isHittable { app.swipeUp() }
        XCTAssertTrue(element.isHittable)
    }

    private func keep(_ app: XCUIApplication, _ name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
