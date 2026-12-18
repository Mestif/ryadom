import XCTest

/// п.19: the first launch without a journal (`-ryadom-ui-onboarding`) walks through name, family, currency,
/// expense categories, budget and Apple Pay to «Сегодня»; a phone with a journal goes straight to «Сегодня».
final class OnboardingUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    private func launch(_ extra: [String] = [], language: String = "ru") -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-ryadom-ui-testing", "-ryadom-ui-onboarding", "-AppleLanguages", "(\(language))"] + extra
        app.launch()
        return app
    }

    func testFirstLaunchWalksThroughToToday() {
        let app = launch(["-lastWalletPaymentAt", "0", "-lastWalletFailure", ""])
        let title = app.staticTexts["onboarding-title"]
        XCTAssertTrue(title.waitForExistence(timeout: 5))
        XCTAssertEqual(title.label, "Добро пожаловать")
        XCTAssertEqual(app.descendants(matching: .any)["onboarding-progress"].label, "Шаг 1 из 6")
        XCTAssertFalse(app.buttons["close-onboarding"].exists, "The first launch has no «Закрыть»; every step has «Пропустить»")
        XCTAssertFalse(app.buttons["onboarding-next"].isEnabled, "«Далее» waits for a name")
        keep(app, "1-name")
        let name = app.textFields["onboarding-name"]
        name.tap()
        name.typeText("Аня")
        app.buttons["onboarding-next"].tap()

        XCTAssertTrue(app.buttons["onboarding-create-family"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["onboarding-join-family"].exists)
        XCTAssertEqual(app.descendants(matching: .any)["onboarding-progress"].label, "Шаг 2 из 6")
        keep(app, "2-family")
        app.buttons["onboarding-skip"].tap()

        let euro = app.buttons["onboarding-currency-EUR"]
        XCTAssertTrue(euro.waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["onboarding-currency-BYN"].isSelected)
        euro.tap()
        XCTAssertTrue(euro.isSelected)
        keep(app, "3-currency")
        app.buttons["onboarding-next"].tap()

        let dining = app.switches["onboarding-category-dining"]
        XCTAssertTrue(dining.waitForExistence(timeout: 5))
        XCTAssertEqual(title.label, "Что вы учитываете?")
        XCTAssertEqual(dining.value as? String, "1")
        let control = dining.switches.firstMatch
        (control.exists ? control : dining).tap()
        XCTAssertEqual(dining.value as? String, "0")
        keep(app, "4-categories")
        app.buttons["onboarding-next"].tap()

        let budget = app.textFields["onboarding-budget"]
        XCTAssertTrue(budget.waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["EUR"].exists, "The budget is in the currency just chosen")
        budget.tap()
        budget.typeText("1500,5")
        keep(app, "5-budget")
        app.buttons["onboarding-next"].tap()

        let setup = app.buttons["onboarding-apple-pay-setup"]
        XCTAssertTrue(setup.waitForExistence(timeout: 5))
        keep(app, "6-apple-pay")
        setup.tap()
        XCTAssertTrue(app.buttons["open-shortcuts"].waitForExistence(timeout: 5), "The existing Apple Pay page")
        app.navigationBars.buttons.element(boundBy: 0).tap()
        XCTAssertTrue(app.buttons["onboarding-finish"].waitForExistence(timeout: 5))
        app.buttons["onboarding-finish"].tap()

        // «Сегодня» with what was chosen.
        let settings = app.buttons["open-settings"]
        XCTAssertTrue(settings.waitForExistence(timeout: 5))
        XCTAssertFalse(app.staticTexts["onboarding-title"].exists)
        let remainder = app.descendants(matching: .any)["finance-budget-remainder"].firstMatch
        XCTAssertTrue(remainder.waitForExistence(timeout: 5))
        XCTAssertTrue(remainder.label.contains("500,50 EUR"), "The month budget is on the finance card: \(remainder.label)")
        keep(app, "7-today")
        app.buttons["quick-expense"].firstMatch.tap()
        XCTAssertTrue(app.buttons["category-groceries"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["category-dining"].exists)
        app.buttons["Отмена"].tap()
        settings.tap()
        XCTAssertTrue(app.buttons["open-my-name"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["open-my-name"].label.contains("Аня"))
        XCTAssertTrue(app.buttons["open-currencies"].label.contains("EUR"))
    }

    func testExistingJournalGoesStraightToToday() {
        let app = launch(["-ryadom-ui-sample"])
        XCTAssertTrue(app.buttons["open-settings"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.staticTexts["onboarding-title"].exists)
        XCTAssertFalse(app.textFields["onboarding-name"].exists)
    }

    func testReplayFromSettingsShowsCurrentValues() {
        let app = launch(["-ryadom-ui-sample"])
        app.buttons["open-settings"].tap()
        let replay = app.buttons["replay-onboarding"]
        XCTAssertTrue(replay.waitForExistence(timeout: 5))
        reach(replay, in: app)
        replay.tap()

        XCTAssertTrue(app.staticTexts["onboarding-title"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["close-onboarding"].exists)
        app.buttons["onboarding-skip"].tap()
        XCTAssertTrue(app.buttons["onboarding-create-family"].waitForExistence(timeout: 5))
        app.buttons["onboarding-skip"].tap()
        XCTAssertTrue(app.buttons["onboarding-currency-BYN"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["onboarding-currency-BYN"].isSelected)
        app.buttons["onboarding-next"].tap()
        XCTAssertTrue(app.switches["onboarding-category-groceries"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.switches["onboarding-category-dining"].exists)
        app.buttons["onboarding-skip"].tap()
        let budget = app.textFields["onboarding-budget"]
        XCTAssertTrue(budget.waitForExistence(timeout: 5))
        XCTAssertEqual(budget.value as? String, "600,00", "This month's budget is filled in")
        keep(app, "replay-budget")
        app.buttons["onboarding-next"].tap()
        XCTAssertTrue(app.buttons["onboarding-finish"].waitForExistence(timeout: 5))
        XCTAssertEqual(app.buttons["onboarding-finish"].label, "Готово")
        app.buttons["onboarding-finish"].tap()
        XCTAssertTrue(app.buttons["close-settings"].waitForExistence(timeout: 5), "Back in «Настройки»")

        // «Закрыть» leaves at any step.
        reach(replay, in: app)
        replay.tap()
        XCTAssertTrue(app.buttons["close-onboarding"].waitForExistence(timeout: 5))
        app.buttons["close-onboarding"].tap()
        XCTAssertTrue(app.buttons["close-settings"].waitForExistence(timeout: 5))
    }

    func testEveryDesignAndLanguage() {
        let runs: [(design: String, language: String, welcome: String, categories: String, car: String)] = [
            ("confident", "ru", "Добро пожаловать", "Что вы учитываете?", "Авто"),
            ("calmBank", "en", "Welcome", "What do you track?", "Car"),
            ("confident", "es", "Te damos la bienvenida", "¿Qué gastos registras?", "Coche"),
            ("calmBank", "ru", "Добро пожаловать", "Что вы учитываете?", "Авто")
        ]
        for run in runs {
            let app = launch(["-ryadom.design", run.design], language: run.language)
            let title = app.staticTexts["onboarding-title"]
            XCTAssertTrue(title.waitForExistence(timeout: 5), run.design)
            XCTAssertEqual(title.label, run.welcome)
            keep(app, "design-\(run.design)-\(run.language)-1")
            app.buttons["onboarding-skip"].tap()
            XCTAssertTrue(app.buttons["onboarding-create-family"].waitForExistence(timeout: 5))
            keep(app, "design-\(run.design)-\(run.language)-2")
            app.buttons["onboarding-skip"].tap()
            XCTAssertTrue(app.buttons["onboarding-currency-BYN"].waitForExistence(timeout: 5))
            app.buttons["onboarding-skip"].tap()
            XCTAssertTrue(app.switches["onboarding-category-dining"].waitForExistence(timeout: 5))
            XCTAssertEqual(title.label, run.categories)
            let car = app.switches["onboarding-category-car"]
            reach(car, in: app)
            XCTAssertEqual(car.label, run.car)
            keep(app, "design-\(run.design)-\(run.language)-4")
            app.terminate()
        }
    }

    func testLargestTextInTheDarkTheme() {
        let app = launch(["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL",
                          "-ryadom.theme", "midnight"])
        XCTAssertTrue(app.staticTexts["onboarding-title"].waitForExistence(timeout: 5))
        keep(app, "large-1-name")
        let name = app.textFields["onboarding-name"]
        reach(name, in: app)
        name.tap()
        name.typeText("Аня")
        keep(app, "large-1-keyboard")
        XCTAssertTrue(app.buttons["onboarding-next"].isHittable, "«Далее» stays above the keyboard")
        app.buttons["onboarding-next"].tap()

        XCTAssertTrue(app.buttons["onboarding-create-family"].waitForExistence(timeout: 5))
        keep(app, "large-2-family")
        reach(app.buttons["onboarding-join-family"], in: app)
        keep(app, "large-2-family-end")
        app.buttons["onboarding-skip"].tap()

        XCTAssertTrue(app.buttons["onboarding-currency-BYN"].waitForExistence(timeout: 5))
        keep(app, "large-3-currency")
        app.buttons["onboarding-next"].tap()
        let categories = app.switches["onboarding-category-groceries"]
        XCTAssertTrue(categories.waitForExistence(timeout: 5))
        reach(categories, in: app)
        keep(app, "large-4-categories")
        app.buttons["onboarding-skip"].tap()

        let budget = app.textFields["onboarding-budget"]
        XCTAssertTrue(budget.waitForExistence(timeout: 5))
        reach(budget, in: app)
        budget.tap()
        budget.typeText("900")
        keep(app, "large-5-budget")
        XCTAssertTrue(app.buttons["onboarding-next"].isHittable)
        app.buttons["onboarding-next"].tap()

        let setup = app.buttons["onboarding-apple-pay-setup"]
        XCTAssertTrue(setup.waitForExistence(timeout: 5))
        keep(app, "large-6-apple-pay")
        XCTAssertTrue(app.buttons["onboarding-finish"].isHittable)
        app.buttons["onboarding-finish"].tap()
        XCTAssertTrue(app.buttons["open-settings"].waitForExistence(timeout: 5))
    }

    // MARK: Helpers

    /// Scrolls towards the element until it can be tapped, with short drags that do not jump over it.
    /// The buttons at the bottom of a step cover the page scrolling under them, so the element has to clear them.
    private func reach(_ element: XCUIElement, in app: XCUIApplication) {
        func clear() -> Bool {
            guard element.isHittable else { return false }
            let bar = [app.buttons["onboarding-next"], app.buttons["onboarding-skip"], app.buttons["onboarding-finish"]]
                .filter(\.exists).map(\.frame.minY).min()
            return bar.map { element.frame.maxY <= $0 } ?? true
        }
        var drags = 0
        while !clear() && drags < 16 {
            let window = app.windows.firstMatch
            let below = element.exists ? element.frame.midY > window.frame.midY : true
            let top = window.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.3))
            let middle = window.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.55))
            if below {
                middle.press(forDuration: 0.05, thenDragTo: top, withVelocity: .slow, thenHoldForDuration: 0.3)
            } else {
                top.press(forDuration: 0.05, thenDragTo: middle, withVelocity: .slow, thenHoldForDuration: 0.3)
            }
            drags += 1
        }
        XCTAssertTrue(clear(), "\(element) is reachable")
    }

    private func keep(_ app: XCUIApplication, _ name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
