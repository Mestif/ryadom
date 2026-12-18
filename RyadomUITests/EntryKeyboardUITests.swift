import XCTest

final class EntryKeyboardUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    func testConfidentLightEnglish() {
        checkForms(design: "confident", theme: "original", locale: "en_US",
                   expenseTitle: "Add", incomeTitle: "Add income", repeatTitle: "Make Recurring", cancel: "Cancel")
    }

    func testCalmLightRussianWithAX5() {
        checkForms(design: "calmBank", theme: "original", locale: "ru_BY", largeText: true,
                   expenseTitle: "Добавить", incomeTitle: "Добавить доход", repeatTitle: "Повторять", cancel: "Отмена")
    }

    func testConfidentDarkSpanishWithAX5() {
        checkForms(design: "confident", theme: "midnight", locale: "es_ES", largeText: true,
                   expenseTitle: "Añadir", incomeTitle: "Añadir ingreso", repeatTitle: "Hacer periódica", cancel: "Cancelar")
    }

    func testCalmDarkEnglish() {
        checkForms(design: "calmBank", theme: "midnight", locale: "en_US",
                   expenseTitle: "Add", incomeTitle: "Add income", repeatTitle: "Make Recurring", cancel: "Cancel")
    }

    private func checkForms(design: String, theme: String, locale: String, largeText: Bool = false,
                            expenseTitle: String, incomeTitle: String, repeatTitle: String, cancel: String) {
        let app = XCUIApplication()
        let language = locale.prefix(2)
        app.launchArguments = ["-ryadom-ui-testing", "-ryadom-ui-income", "-ryadom-ui-reset-card",
                               "-ryadom.design", design, "-ryadom.theme", theme,
                               "-AppleLanguages", "(\(language))", "-AppleLocale", locale]
        if largeText {
            app.launchArguments += ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]
        }
        app.launch()

        for (shortcut, title, categoryID) in [("quick-expense", expenseTitle, "category-groceries"),
                                              ("quick-income", incomeTitle, "category-income-salary")] {
            let open = app.buttons[shortcut].firstMatch
            XCTAssertTrue(open.waitForExistence(timeout: UIWait.launch))
            open.tap()

            let amount = app.textFields["entry-amount"]
            let keyboard = app.keyboards.firstMatch
            let add = app.buttons["add-entry"]
            let checkmark = app.buttons["save-entry"]
            let form = app.scrollViews["entry-form-scroll"]
            XCTAssertTrue(keyboard.waitForExistence(timeout: UIWait.launch))
            XCTAssertEqual(add.label, title)
            XCTAssertFalse(add.isEnabled)
            XCTAssertFalse(checkmark.isEnabled)
            let hint = app.staticTexts["entry-category-required"]
            XCTAssertFalse(hint.exists)
            XCTAssertGreaterThanOrEqual(add.frame.height, 50)
            XCTAssertGreaterThanOrEqual(add.frame.width, form.frame.width - 37)
            XCTAssertLessThanOrEqual(add.frame.maxY, keyboard.frame.minY + 1)
            keep(app, "\(shortcut)-empty")

            amount.typeText("0")
            XCTAssertFalse(add.isEnabled)
            amount.typeText("12")
            XCTAssertFalse(add.isEnabled)
            XCTAssertFalse(checkmark.isEnabled)
            XCTAssertTrue(hint.waitForExistence(timeout: 5))

            // Owner fix: any scroll of the form hides the keyboard; the amount and «Добавить» stay.
            let typed = amount.value as? String
            form.swipeUp(velocity: .slow)
            XCTAssertTrue(keyboard.waitForNonExistence(timeout: 5), "The keyboard hides on a scroll")
            XCTAssertEqual(amount.value as? String, typed, "The amount stays")
            XCTAssertTrue(add.isHittable, "«Добавить» stays at the bottom")
            keep(app, "\(shortcut)-scrolled")
            amount.tap()
            XCTAssertTrue(keyboard.waitForExistence(timeout: 5), "The amount field brings it back")
            XCTAssertEqual(amount.value as? String, typed)

            let recurring = app.buttons["make-recurring"]
            for _ in 0..<8 where !recurring.isHittable || recurring.frame.maxY > add.frame.minY {
                form.swipeUp(velocity: .fast)
            }
            XCTAssertFalse(keyboard.exists)
            XCTAssertTrue(recurring.isHittable)
            XCTAssertLessThanOrEqual(recurring.frame.maxY, add.frame.minY)
            XCTAssertEqual(recurring.label, repeatTitle)
            keep(app, "\(shortcut)-recurring")
            recurring.tap()

            let draftAmount = app.textFields["recurring-amount"]
            XCTAssertTrue(draftAmount.waitForExistence(timeout: 5))
            XCTAssertEqual((draftAmount.value as? String)?.filter(\.isNumber), "1200")
            app.navigationBars.buttons[cancel].firstMatch.tap()
            XCTAssertTrue(draftAmount.waitForNonExistence(timeout: 5))
            let category = app.buttons[categoryID]
            for _ in 0..<8 where !category.isHittable { form.swipeDown(velocity: .fast) }
            XCTAssertTrue(category.isHittable)
            XCTAssertFalse(category.isSelected)
            // At AX5 the amount is above the screen by now; there the keyboard is already hidden by the scroll.
            let bothShown = amount.isHittable && amount.frame.minY >= app.navigationBars.firstMatch.frame.maxY
            if bothShown {
                amount.tap()
                XCTAssertTrue(keyboard.waitForExistence(timeout: 5))
            }
            category.tap()
            if bothShown {
                XCTAssertTrue(keyboard.waitForNonExistence(timeout: 5), "A category hides the keyboard")
            }
            XCTAssertFalse(keyboard.exists)
            XCTAssertTrue(add.isEnabled)
            XCTAssertTrue(checkmark.isEnabled)
            XCTAssertFalse(hint.exists)
            add.tap()
            XCTAssertTrue(amount.waitForNonExistence(timeout: 5))
        }
    }

    private func keep(_ app: XCUIApplication, _ name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
