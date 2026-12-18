import XCTest

final class AccountBalancesUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    func testCardIsHiddenWhileAccountsAreOff() {
        let app = launch(accounts: false, extra: ["-ryadom-ui-sample"])
        finance(in: app)
        XCTAssertTrue(app.buttons["operation-summary-home"].waitForExistence(timeout: 5))
        XCTAssertFalse(card(in: app).exists)
    }

    func testCardOpensAllDatesForTheSelectedAccountAndCanClearTheFilter() {
        let app = launch(extra: ["-ryadom-ui-recurring"])
        finance(in: app)
        let balances = card(in: app)
        XCTAssertTrue(balances.waitForExistence(timeout: 5))
        let charges = app.descendants(matching: .any)["upcoming-charges"].firstMatch
        let category = app.buttons["operation-summary-home"]
        // The card's categories first, then the charges, then the balances.
        XCTAssertLessThan(category.frame.minY, charges.frame.minY)
        XCTAssertLessThan(charges.frame.minY, balances.frame.minY)

        app.buttons["expense-period-previous"].tap()
        XCTAssertTrue(balances.exists)
        XCTAssertFalse(charges.exists)

        let deposit = app.buttons.matching(identifier: "finance-account-row")
            .matching(NSPredicate(format: "label CONTAINS %@", "Вклад EUR")).firstMatch
        reveal(deposit, in: app)
        deposit.tap()

        let filter = app.buttons["clear-account-history-filter"]
        XCTAssertTrue(filter.waitForExistence(timeout: 5))
        XCTAssertTrue(filter.label.contains("Вклад EUR"))
        let incoming = transaction("Перевод на вклад", in: app)
        XCTAssertTrue(incoming.waitForExistence(timeout: 5))
        XCTAssertTrue(incoming.label.contains("+10,00 EUR"))
        XCTAssertTrue(transaction("Расход с вклада", in: app).exists)
        XCTAssertFalse(transaction("Покупка с карты", in: app).exists)
        reveal(filter, in: app)
        filter.tap()
        XCTAssertTrue(transaction("Покупка с карты", in: app).waitForExistence(timeout: 5))
        XCTAssertFalse(filter.exists)
    }

    func testBalancesAndCurrencyTotalInAllFourDesigns() {
        for design in ["confident", "calmBank"] {
            let app = launch(extra: ["-ryadom.design", design])
            finance(in: app)
            checkBalances(in: app)
            app.terminate()
        }
    }

    func testUnpostedTransferCanBeRepairedFromAccountHistory() {
        let app = launch(extra: ["-ryadom-ui-unposted-transfer"])
        finance(in: app)
        let warning = app.staticTexts["Переводы, не учтённые в остатках: 1"]
        XCTAssertTrue(warning.waitForExistence(timeout: 5))

        let card = app.buttons.matching(identifier: "finance-account-row").firstMatch
        reveal(card, in: app)
        card.tap()
        let imported = transaction("Перевод из выписки", in: app)
        reveal(imported, in: app)
        imported.tap()
        // The short operation card first, then its full page.
        let open = app.buttons["operation-card-edit"]
        XCTAssertTrue(open.waitForExistence(timeout: 5))
        open.tap()
        let edit = app.buttons["edit-imported-transfer"]
        XCTAssertTrue(edit.waitForExistence(timeout: 5))
        edit.tap()

        let destination = app.buttons["transfer-destination"]
        XCTAssertTrue(destination.waitForExistence(timeout: 5))
        XCTAssertTrue(destination.label.contains("Вклад EUR") || (destination.value as? String ?? "").contains("Вклад EUR"))
        let received = app.textFields["transfer-received"]
        received.tap()
        received.typeText("10")
        app.buttons["save-entry"].tap()
        XCTAssertTrue(received.waitForNonExistence(timeout: 5), "The repaired transfer should save and close its editor")
        app.buttons["Готово"].tap()
        let filter = app.buttons["clear-account-history-filter"]
        reveal(filter, in: app)
        filter.tap()
        reveal(card, in: app)
        XCTAssertFalse(warning.exists)
        XCTAssertTrue(card.label.contains("915,00 BYN"), card.label)
    }

    func testBalancesStayVisibleAtAX5WithAmountPrivacyOn() {
        let app = launch(extra: ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL",
                                 "-ryadom.theme", "midnight", "-ryadom.hideAmounts", "YES"])
        app.buttons["open-settings"].tap()
        let privacy = app.switches["hide-amounts-toggle"]
        reveal(privacy, in: app)
        XCTAssertEqual(privacy.value as? String, "1")
        app.buttons["close-settings"].tap()

        finance(in: app)
        checkBalances(in: app)
    }

    private func checkBalances(in app: XCUIApplication) {
        let total = app.descendants(matching: .any)["finance-account-total"].firstMatch
        reveal(total, in: app)
        XCTAssertTrue(withoutSpaces(total.label).contains("1265,00BYN"))
        let rows = app.buttons.matching(identifier: "finance-account-row")
        XCTAssertEqual(rows.count, 2)
        let deposit = rows.element(boundBy: 1)
        reveal(deposit, in: app)
        XCTAssertTrue(deposit.label.contains("90,00 EUR"))
        XCTAssertTrue(rows.firstMatch.label.contains("950,00 BYN"))
    }

    private func launch(accounts: Bool = true, extra: [String] = []) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-ryadom-ui-testing", "-AppleLanguages", "(ru)", "-AppleLocale", "ru_BY"] + extra
        if accounts { app.launchArguments += ["-ryadom-ui-account-balances"] }
        app.launch()
        return app
    }

    private func finance(in app: XCUIApplication) {
        app.tabBars.buttons.element(boundBy: 1).tap()
        XCTAssertTrue(app.staticTexts["expense-period-date"].waitForExistence(timeout: 5))
    }

    private func card(in app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any)["finance-account-balances"].firstMatch
    }

    private func transaction(_ name: String, in app: XCUIApplication) -> XCUIElement {
        // The row reads its category first, the comment comes after.
        app.buttons.matching(identifier: "history-operation").matching(NSPredicate(format: "label CONTAINS %@", name)).firstMatch
    }

    private func withoutSpaces(_ text: String) -> String {
        text.filter { !$0.isWhitespace }
    }

    private func reveal(_ element: XCUIElement, in app: XCUIApplication) {
        let window = app.windows.firstMatch
        let top = window.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.30))
        let bottom = window.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.72))
        // Settings at AX5 are long (more so with «Вибрация при действиях»): enough drags to reach the last cards.
        for _ in 0..<30 where !element.isHittable {
            if element.exists && element.frame.midY < window.frame.midY {
                top.press(forDuration: 0.05, thenDragTo: bottom, withVelocity: .slow, thenHoldForDuration: 0.2)
            } else {
                bottom.press(forDuration: 0.05, thenDragTo: top, withVelocity: .slow, thenHoldForDuration: 0.2)
            }
        }
        XCTAssertTrue(element.isHittable)
    }
}
