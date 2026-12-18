import XCTest

/// Walks every screen in Spanish and English and lists text still in Russian. User data in the sample
/// journal is localized too, so any Cyrillic left on screen is a missing translation.
final class LocalizationUITests: XCTestCase {
    private var found: [String: Set<String>] = [:]
    private var visited: [String] = []
    private var language = ""

    override func setUp() {
        continueAfterFailure = true
    }

    func testSpanish() { walk(language: "es") }
    func testEnglish() { walk(language: "en") }

    /// The scanner must see Russian where Russian is expected, or a clean report means nothing.
    func testScannerSeesRussian() {
        found = [:]
        let app = launch("ru", extra: [])
        scan(app, "today")
        XCTAssertFalse(found["today"]?.isEmpty ?? true)
    }

    private func walk(language: String) {
        found = [:]
        visited = []
        self.language = language
        let app = launch(language, extra: ["-ryadom.categoryBudgets", "YES"])
        for tab in 0..<4 {
            app.tabBars.buttons.element(boundBy: tab).tap()
            scanScrolling(app, "tab\(tab)")
        }
        app.tabBars.buttons.element(boundBy: 3).tap()
        sheet(app, "new-list", "list-editor")
        app.tabBars.buttons.element(boundBy: 2).tap()
        sheet(app, "new-event", "event-editor")
        app.tabBars.buttons.element(boundBy: 0).tap()
        sheet(app, "quick-expense", "expense-form")
        sheet(app, "edit-budget", "budget-editor")
        sheet(app, "open-inbox", "inbox")
        app.tabBars.buttons.element(boundBy: 1).tap()
        if reach(app.buttons["open-reports"], in: app) {
            app.buttons["open-reports"].tap()
            scanScrolling(app, "reports")
            back(app)
        }

        app.buttons["open-settings"].tap()
        scanScrolling(app, "settings")
        // «Счета» is a family option; the page appears once it is on.
        let accounts = app.switches["use-accounts"]
        if reach(accounts, in: app), (accounts.value as? String) == "0" { accounts.tap(); sleep(1) }
        for page in ["open-my-name", "open-apple-pay-setup", "open-categories", "open-statement-import",
                     "open-operation-export", "open-recurring-payments", "open-appearance", "open-accounts",
                     "open-currencies"] {
            // Settings is a sheet: a swipe down at its top closes it, so each page starts from a fresh sheet.
            reopenSettings(app)
            let link = app.buttons[page]
            guard reach(link, in: app) else { continue }
            link.tap()
            sleep(1)
            scanScrolling(app, page)
            // «Настроить карточку» is one level deeper, under «Внешний вид».
            let setup = app.buttons["open-finance-card-setup"]
            if page == "open-appearance", reach(setup, in: app) {
                setup.tap()
                sleep(1)
                scanScrolling(app, "finance-card-setup")
                back(app)
            }
            back(app)
        }
        app.terminate()

        let onboarding = launch(language, extra: ["-ryadom-ui-onboarding"], sample: false)
        for step in 0..<10 {
            visited.append("onboarding-\(step)")
            let shot = XCTAttachment(screenshot: onboarding.screenshot())
            shot.name = "\(language)-onboarding-\(step)"
            shot.lifetime = .keepAlways
            add(shot)
            scan(onboarding, "onboarding-\(step)")
            let next = onboarding.buttons["onboarding-next"]
            let name = onboarding.textFields["onboarding-name"]
            if name.exists, next.exists, !next.isEnabled {
                name.tap()
                name.typeText("Ana")
            }
            if next.waitForExistence(timeout: 2), next.isEnabled, next.isHittable {
                next.tap()
            } else if onboarding.buttons["onboarding-skip"].exists, onboarding.buttons["onboarding-skip"].isHittable {
                onboarding.buttons["onboarding-skip"].tap()
            } else {
                break
            }
            sleep(1)
        }
        onboarding.terminate()

        let report = found.sorted { $0.key < $1.key }.map { "\($0.key): \($0.value.sorted().joined(separator: " | "))" }
            .joined(separator: "\n")
        let attachment = XCTAttachment(string: (report.isEmpty ? "clean" : report) + "\n\nvisited: " + visited.joined(separator: ", "))
        attachment.name = "cyrillic-\(language)"
        attachment.lifetime = .keepAlways
        add(attachment)
        XCTAssertTrue(found.isEmpty, "Russian text in \(language):\n\(report)")
    }

    private func launch(_ language: String, extra: [String], sample: Bool = true) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-ryadom-ui-testing"] + (sample ? ["-ryadom-ui-sample"] : []) + ["-AppleLanguages", "(\(language))",
                               "-AppleLocale", language == "es" ? "es_ES" : "en_US"] + extra
        app.launch()
        XCTAssertTrue(app.tabBars.firstMatch.waitForExistence(timeout: UIWait.launch) || extra.contains("-ryadom-ui-onboarding"))
        return app
    }

    private func sheet(_ app: XCUIApplication, _ id: String, _ name: String) {
        let button = app.buttons[id].firstMatch
        guard reach(button, in: app, up: true) || reach(button, in: app) else { return }
        button.tap()
        sleep(1)
        scanScrolling(app, name)
        app.swipeDown(velocity: .fast)
        if app.navigationBars.buttons.count > 0, app.sheets.count == 0 {
            // A sheet that did not close on a swipe has a cancel button in its bar.
            let cancel = app.navigationBars.buttons.element(boundBy: 0)
            if cancel.exists, cancel.isHittable, !app.tabBars.firstMatch.isHittable { cancel.tap() }
        }
        sleep(1)
    }

    private func reopenSettings(_ app: XCUIApplication) {
        let open = app.buttons["open-settings"]
        for _ in 0..<4 where !(open.exists && open.isHittable) { app.swipeDown(velocity: .fast); sleep(1) }
        guard open.exists, open.isHittable else { return }
        open.tap()
        sleep(1)
    }

    private func back(_ app: XCUIApplication) {
        let bar = app.navigationBars.firstMatch.buttons.element(boundBy: 0)
        if bar.exists, bar.isHittable { bar.tap() }
        sleep(1)
    }

    @discardableResult
    private func reach(_ element: XCUIElement, in app: XCUIApplication, up: Bool = false) -> Bool {
        for _ in 0..<6 {
            if element.exists, element.isHittable { return true }
            up ? app.swipeDown() : app.swipeUp()
        }
        return element.exists && element.isHittable
    }

    private func scanScrolling(_ app: XCUIApplication, _ screen: String) {
        visited.append(screen)
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = "\(language)-\(screen)"
        shot.lifetime = .keepAlways
        add(shot)
        scan(app, screen)
        for step in 1...4 {
            app.swipeUp()
            scan(app, "\(screen)+\(step)")
        }
        for _ in 1...5 { app.swipeDown() }
    }

    private func scan(_ app: XCUIApplication, _ screen: String) {
        let tree = app.debugDescription
        for line in tree.split(separator: "\n") where line.range(of: "[А-Яа-яЁё]", options: .regularExpression) != nil {
            let text = String(line).trimmingCharacters(in: .whitespaces)
            found[screen.components(separatedBy: "+").first ?? screen, default: []].insert(String(text.prefix(160)))
        }
    }
}
