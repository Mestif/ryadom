import XCTest

final class AccountsUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    func testAccountsAreOptInAndTransferUpdatesBothBalances() {
        let app = XCUIApplication()
        app.launchArguments = ["-ryadom-ui-testing", "-AppleLanguages", "(ru)", "-AppleLocale", "ru_BY"]
        app.launch()

        app.buttons["quick-expense"].firstMatch.tap()
        XCTAssertTrue(app.textFields["entry-amount"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.descendants(matching: .any)["entry-account"].firstMatch.exists)
        app.buttons["Отмена"].tap()

        let settings = app.buttons["open-settings"]
        XCTAssertTrue(settings.waitForExistence(timeout: 5))
        settings.tap()
        let toggle = app.switches["use-accounts"]
        reveal(toggle, in: app)
        XCTAssertEqual(toggle.value as? String, "0")
        // Tap the switch itself once the list has stopped after the swipes (a tap while it still glides only stops
        // it), and tap again only if it is still off after a long wait, so a slow first tap is never undone.
        for _ in 0..<3 where toggle.value as? String != "1" {
            sleep(1)
            toggle.coordinate(withNormalizedOffset: CGVector(dx: 0.93, dy: 0.5)).tap()
            let on = expectation(for: NSPredicate(format: "value == '1'"), evaluatedWith: toggle)
            _ = XCTWaiter.wait(for: [on], timeout: 8)
        }
        XCTAssertEqual(toggle.value as? String, "1")
        let manage = app.buttons["open-accounts"]
        reveal(manage, in: app)
        manage.tap()

        let add = app.buttons["add-account"]
        XCTAssertTrue(add.waitForExistence(timeout: 5))
        let hint = app.staticTexts["second-account-transfer-hint"]
        XCTAssertTrue(hint.exists)
        XCTAssertFalse(app.buttons["new-transfer"].exists)
        add.tap()
        let name = app.textFields["account-name"]
        XCTAssertTrue(name.waitForExistence(timeout: 5))
        name.tap()
        name.typeText("Pocket")
        let opening = app.textFields["account-balance"]
        opening.tap()
        opening.typeText("100")
        app.buttons["save-account"].tap()

        let transfer = app.buttons["new-transfer"]
        XCTAssertTrue(transfer.waitForExistence(timeout: 5))
        XCTAssertFalse(hint.exists)
        transfer.tap()
        let debit = app.textFields["entry-amount"]
        XCTAssertTrue(debit.waitForExistence(timeout: 5))
        debit.tap()
        debit.typeText("15")
        let destination = app.buttons["transfer-destination"]
        destination.tap()
        let pocket = app.buttons["Pocket · BYN"].firstMatch
        XCTAssertTrue(pocket.waitForExistence(timeout: 5))
        pocket.tap()
        let credit = app.textFields["transfer-received"]
        credit.tap()
        credit.typeText("15")
        app.buttons["save-entry"].tap()

        XCTAssertTrue(transfer.waitForExistence(timeout: 5))
        let account = app.buttons["account-Pocket"]
        assertBalance("115,00 BYN", in: account)
        assertBalance("-15,00 BYN", in: app.buttons["account-Основной счёт"])
        account.tap()
        let archive = app.buttons["Архивировать счёт"]
        XCTAssertTrue(archive.waitForExistence(timeout: 5))
        archive.tap()
        XCTAssertTrue(app.staticTexts["Архив счетов"].waitForExistence(timeout: 5))
        XCTAssertTrue(hint.waitForExistence(timeout: 5))
        XCTAssertFalse(transfer.exists)
        assertBalance("115,00 BYN", in: account)
    }

    func testEditingExistingAccountsSetsTheirCurrentBalancesAndFinanceTotal() {
        let app = XCUIApplication()
        app.launchArguments = ["-ryadom-ui-testing", "-ryadom-ui-account-balances",
                               "-AppleLanguages", "(ru)", "-AppleLocale", "ru_BY"]
        app.launch()

        app.buttons["open-settings"].tap()
        let manage = app.buttons["open-accounts"]
        reveal(manage, in: app)
        manage.tap()

        let card = app.buttons["account-Карта"]
        XCTAssertTrue(card.waitForExistence(timeout: 5))
        assertBalance("950,00 BYN", in: card)
        editOpening("200", of: card, in: app)
        assertBalance("200,00 BYN", in: card)

        let deposit = app.buttons["account-Вклад EUR"]
        editOpening("-10", of: deposit, in: app)
        assertBalance("-10,00 EUR", in: deposit)

        app.navigationBars.buttons.firstMatch.tap()
        app.buttons["close-settings"].tap()
        app.tabBars.buttons.element(boundBy: 1).tap()
        let total = app.descendants(matching: .any)["finance-account-total"].firstMatch
        reveal(total, in: app)
        XCTAssertTrue(total.label.contains("165,00 BYN"), total.label)
    }

    func testSwipeDeletesAnEmptyArchivedAccountAndUndoRestoresIt() {
        let app = openExistingAccounts()
        let archived = app.buttons["account-Архив USD"]
        reveal(archived, in: app)
        archived.swipeLeft()
        let delete = app.buttons["swipe-delete-account"]
        XCTAssertTrue(delete.waitForExistence(timeout: 5))
        delete.tap()
        let undo = app.buttons["undo-deletion"]
        XCTAssertTrue(undo.waitForExistence(timeout: 4))
        XCTAssertFalse(archived.exists)
        undo.tap()
        XCTAssertTrue(archived.waitForExistence(timeout: 5))
        assertBalance("500,00 USD", in: archived)
    }

    func testEditorProtectsPrimaryAndRemovesDeletedAccountFromBalances() {
        let app = openExistingAccounts()
        let primary = app.buttons["account-Карта"]
        XCTAssertTrue(primary.waitForExistence(timeout: 5))
        primary.tap()
        let delete = app.buttons["delete-account"]
        reveal(delete, in: app)
        XCTAssertFalse(delete.isEnabled)
        app.buttons["Отмена"].tap()

        let deposit = app.buttons["account-Вклад EUR"]
        reveal(deposit, in: app)
        deposit.tap()
        reveal(delete, in: app)
        delete.tap()
        let confirm = app.buttons["confirm-account-removal"]
        XCTAssertTrue(confirm.waitForExistence(timeout: 5))
        confirm.tap()
        XCTAssertTrue(delete.waitForNonExistence(timeout: 5))
        assertBalance("985,00 BYN", in: primary)
        XCTAssertFalse(deposit.exists)
    }

    private func openExistingAccounts() -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-ryadom-ui-testing", "-ryadom-ui-account-balances",
                               "-AppleLanguages", "(ru)", "-AppleLocale", "ru_BY"]
        app.launch()
        app.buttons["open-settings"].tap()
        let manage = app.buttons["open-accounts"]
        reveal(manage, in: app)
        manage.tap()
        return app
    }

    private func editOpening(_ replacement: String, of account: XCUIElement, in app: XCUIApplication) {
        account.tap()
        let opening = app.textFields["account-balance"]
        XCTAssertTrue(opening.waitForExistence(timeout: 5))
        app.buttons["clear-account-balance"].tap()
        opening.typeText(replacement)
        app.buttons["save-account"].tap()
        XCTAssertTrue(account.waitForExistence(timeout: 5))
        XCTAssertFalse(opening.exists)
    }

    private func assertBalance(_ expected: String, in account: XCUIElement, file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertTrue(account.exists, file: file, line: line)
        let label = account.label.replacingOccurrences(of: "−", with: "-")
        XCTAssertTrue(label.contains(expected) || account.staticTexts[expected].exists, file: file, line: line)
    }

    private func reveal(_ element: XCUIElement, in app: XCUIApplication) {
        // Settings grew with the iCloud and haptics cards: enough swipes to reach «Счета».
        // «Hittable» also holds for a row at the very bottom edge of the sheet, where a tap lands on the edge, not
        // the switch: scroll until it is clear of the bottom too.
        let bottom = app.windows.firstMatch.frame.maxY - 100
        for _ in 0..<20 where !element.isHittable || element.frame.maxY > bottom {
            // The row may be above: the list is lazy, so an element that does not exist yet is looked for below.
            if element.exists, element.frame.midY < app.windows.firstMatch.frame.midY { app.swipeDown() } else { app.swipeUp() }
        }
        XCTAssertTrue(element.isHittable)
    }
}
