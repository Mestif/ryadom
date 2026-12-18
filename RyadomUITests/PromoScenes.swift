import XCTest

/// Scripted scenes for the promo videos. They run only from `promo/scripts/record.sh` (PROMO_RECORD=1), which
/// records the simulator screen meanwhile. Each tap is logged as `PROMO_EVENT {json}` with wall-clock time and
/// normalized coordinates; touches on the app window are also logged by the app itself (`-ryadom-demo-touches`).
final class PromoScenes: XCTestCase {
    private var app: XCUIApplication!
    private var scene = ""
    private let environment = ProcessInfo.processInfo.environment

    /// `PROMO_LANG` (ru, en, es): the language and region of the recording; the app's demo data follows it.
    private var language: String { environment["PROMO_LANG"] ?? "ru" }
    private var locale: String { ["en": "en_US", "es": "es_ES"][language] ?? "ru_BY" }

    /// What the scenes type or look for, in the recording language (the app's own strings and the demo data).
    private func text(_ russian: String) -> String {
        let table: [String: (en: String, es: String)] = [
            "Проверка": ("Test", "Prueba"),
            "Забрать посылку": ("Pick up the parcel", "Recoger el paquete"),
            "Миша": ("Ben", "Diego"),
            "Молоко": ("Milk", "Leche"),
            "Яблоки": ("Apples", "Manzanas"),
            "Готово": ("Done", "Listo"),
            "Когда уведомить": ("Alert time", "Hora del aviso"),
            "За 15": ("15 minutes", "15 minutos")
        ]
        switch language {
        case "en": return table[russian]?.en ?? russian
        case "es": return table[russian]?.es ?? russian
        default: return russian
        }
    }

    override func setUpWithError() throws {
        try XCTSkipUnless(environment["PROMO_RECORD"] == "1", "promo recordings run only from promo/scripts/record.sh")
        continueAfterFailure = false
    }

    // MARK: - Setup (not recorded)

    /// Grants notifications (the system asks on the first reminder) and warms up the first launch.
    func testPrepare() {
        launch("prepare", extra: ["-ryadom-demo-banner", "600"])
        tab(2)
        tap(app.buttons["new-event"])
        type(text("Проверка"), into: app.textFields["event-title"])
        chooseNotification()
        tap(app.buttons["save-event"])
        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        for title in ["Разрешить", "Allow"] where springboard.buttons[title].waitForExistence(timeout: 4) {
            springboard.buttons[title].tap()
            break
        }
        XCTAssertTrue(app.buttons["new-event"].waitForExistence(timeout: 5))
    }

    /// Puts the three widgets on the home screen (`setup-simulator.sh` then moves them to a page of their own, the second): «Покупки» (medium), then «Осталось в бюджете» and
    /// «Напоминания» (small). The app publishes the demo snapshots first (`-ryadom-demo-widgets`).
    func testPrepareWidgets() {
        launch("prepare-widgets", extra: ["-ryadom-demo-widgets"])
        hold(2.0)
        XCUIDevice.shared.press(.home)
        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        hold(1.0)
        for (kind, size) in [("Напоминания", "Малый"), ("Осталось в бюджете", "Малый"), ("Покупки", "Средний")] {
            addWidget(kind, size: size, springboard: springboard)
        }
        XCUIDevice.shared.press(.home)
        hold(1.0)
        print(springboard.debugDescription)
    }

    private func addWidget(_ kind: String, size: String, springboard: XCUIApplication) {
        let screen = springboard.windows.firstMatch
        screen.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.62)).press(forDuration: 1.6)
        hold(1.0)
        let edit = springboard.buttons.matching(NSPredicate(format: "label IN {'Изменить', 'Edit'}")).firstMatch
        if !edit.waitForExistence(timeout: 4) { print(springboard.debugDescription) }
        edit.tap()
        hold(0.8)
        let add = springboard.buttons.matching(NSPredicate(format: "label IN {'Добавить виджет', 'Add Widget'}")).firstMatch
        if !add.waitForExistence(timeout: 4) { print(springboard.debugDescription) }
        add.tap()
        hold(1.2)
        let search = springboard.searchFields.firstMatch
        if !search.waitForExistence(timeout: 4) { print(springboard.debugDescription) }
        search.tap()
        search.typeText("Рядом")
        hold(1.2)
        let appCell = springboard.cells.matching(NSPredicate(format: "label CONTAINS 'Рядом'")).firstMatch
        if appCell.waitForExistence(timeout: 4) {
            appCell.tap()
        } else {
            springboard.buttons.matching(NSPredicate(format: "label CONTAINS 'Рядом'")).firstMatch.tap()
        }
        hold(1.2)
        // The app's page shows one widget kind and size per page: «Покупки», «Осталось в бюджете», «Напоминания»,
        // each small then medium. Page until the wanted one is in front.
        let wanted = springboard.buttons.matching(NSPredicate(format: "label == %@ AND value CONTAINS %@", "Рядом, \(kind)", size)).firstMatch
        let pages = springboard.pageIndicators.matching(NSPredicate(format: "value BEGINSWITH 'с.' OR value BEGINSWITH 'Page'")).firstMatch
        var forward = true
        for _ in 0..<12 where !(wanted.exists && wanted.isHittable) {
            let before = pages.value as? String
            if forward { springboard.swipeLeft() } else { springboard.swipeRight() }
            hold(0.7)
            if pages.value as? String == before { forward.toggle() }
        }
        let confirm = springboard.buttons.matching(NSPredicate(format: "label CONTAINS 'Добавить виджет' OR label CONTAINS 'Add Widget'")).firstMatch
        if !confirm.waitForExistence(timeout: 4) { print(springboard.debugDescription) }
        confirm.tap()
        hold(1.2)
        XCUIDevice.shared.press(.home)
        hold(1.0)
    }

    // MARK: - Scenes

    /// 1. «Сегодня»: the finance card with «Осталось».
    func testToday() {
        launch("today")
        mark()
        hold(4.6)
        finish()
    }

    /// 2. A quick expense: 12,50 → «Продукты» → the card's numbers roll.
    func testExpense() {
        launch("expense")
        mark()
        hold(0.8)
        tap(app.buttons["quick-expense"].firstMatch)
        hold(0.6)
        for key in ["1", "2", language == "en" ? "." : ",", "5", "0"] { tap(app.keys[key], pause: 0.15) }
        tap(app.buttons["category-groceries"].firstMatch)
        hold(0.3)
        tap(app.buttons["save-entry"])
        hold(2.4)
        finish()
    }

    /// 3. Payments to review: confirm one, skip two, «Всё разобрано».
    func testInbox() {
        launch("inbox")
        mark()
        hold(0.6)
        tap(app.buttons["open-inbox"])
        hold(0.6)
        tap(app.buttons["review-payment"].firstMatch)
        hold(0.6)
        tap(app.buttons["save-entry"])
        hold(0.9)
        tap(app.buttons["skip-payment"].firstMatch)
        hold(0.5)
        tap(app.buttons["skip-payment"].firstMatch)
        hold(1.0)
        tap(app.navigationBars.buttons[text("Готово")].firstMatch)
        hold(1.4)
        finish()
    }

    /// 4. «Финансы»: shares by category with what is left of each category budget, then the reports.
    func testReports() {
        launch("reports", extra: ["-ryadom.categoryBudgets", "YES"])
        mark()
        hold(0.5)
        tab(1)
        hold(1.2)
        drag(from: CGVector(dx: 0.5, dy: 0.78), to: CGVector(dx: 0.5, dy: 0.38))
        hold(1.4)
        let reports = app.buttons["open-reports"]
        for _ in 0..<4 where !reports.isHittable { drag(from: CGVector(dx: 0.5, dy: 0.75), to: CGVector(dx: 0.5, dy: 0.5)) }
        tap(reports)
        hold(2.2)
        finish()
    }

    /// 5. A reminder for the partner with a notification; the banner arrives a few seconds later.
    func testReminder() {
        launch("reminder", extra: ["-ryadom-demo-banner", "2"])
        mark()
        hold(0.5)
        tab(2)
        hold(0.7)
        tap(app.buttons["new-event"])
        hold(0.4)
        type(text("Забрать посылку"), into: app.textFields["event-title"])
        tap(app.buttons["event-assignee"])
        tap(app.buttons[text("Миша")].firstMatch, pause: 0.5)
        chooseNotification()
        tap(app.buttons["save-event"])
        hold(8.5)
        finish()
    }

    /// 6a. Shared lists, the first phone: three marks.
    func testListsA() {
        launch("lists-a", extra: ["-ryadom-demo-tab", "lists", "-ryadom-demo-relay", environment["PROMO_RELAY"] ?? "/tmp/ryadom-promo-relay",
                                  "-ryadom-demo-relay-role", "send"])
        hold(0.6)
        mark()
        hold(0.8)
        // Two marks: checking the last item would finish the list and the app moves on to the next one.
        for item in [text("Молоко"), text("Яблоки")] { tap(app.buttons["shopping-\(item)"], pause: 1.0) }
        hold(2.0)
        finish()
    }

    /// 7. Home screen with the widgets (added once by `testPrepareWidgets`).
    func testWidgets() {
        launch("widgets", extra: ["-ryadom-demo-widgets"])
        hold(2.0)
        XCUIDevice.shared.press(.home)
        hold(1.0)
        // The widgets have the second home screen page to themselves (`setup-simulator.sh`). The home
        // button returns to the last page seen; a second press goes to the first page.
        XCUIDevice.shared.press(.home)
        hold(1.0)
        XCUIApplication(bundleIdentifier: "com.apple.springboard").swipeLeft()
        hold(1.0)
        mark()
        hold(4.0)
        finish()
    }

    /// 8. «Внешний вид»: the tap on «Вечер».
    func testTheme() {
        launch("theme", fixedTheme: false)
        tap(app.buttons["open-settings"].firstMatch)
        let appearance = app.buttons["open-appearance"]
        for _ in 0..<8 where !appearance.isHittable { app.swipeUp() }
        tap(appearance)
        XCTAssertTrue(app.buttons["theme-evening"].waitForExistence(timeout: 5))
        hold(0.8)
        mark()
        hold(0.8)
        tap(app.buttons["theme-evening"])
        hold(1.0)
        tap(app.navigationBars.buttons["BackButton"].firstMatch)
        hold(0.6)
        tap(app.buttons["close-settings"])
        hold(1.6)
        finish()
    }

    // MARK: - Helpers

    /// `fixedTheme: false` leaves the theme to the setting (UI testing starts it at «Тёплая»), so a tap in
    /// «Внешний вид» can change it; a launch argument would override the setting.
    private func launch(_ name: String, extra: [String] = [], fixedTheme: Bool = true) {
        scene = name
        app = XCUIApplication()
        let theme = fixedTheme ? ["-ryadom.theme", environment["PROMO_THEME"] ?? "original"] : []
        app.launchArguments = ["-ryadom-ui-testing", "-ryadom-demo", "-ryadom-demo-touches", "-demoDate", "2026-12-17",
                               "-AppleLanguages", "(\(language))", "-AppleLocale", locale] + theme + extra
        app.launch()
        XCTAssertTrue(app.buttons["open-settings"].firstMatch.waitForExistence(timeout: 20))
        hold(0.6)
    }

    private func mark() { log(["kind": "start"]) }
    private func finish() { log(["kind": "end"]) }
    private func hold(_ seconds: TimeInterval) { Thread.sleep(forTimeInterval: seconds) }

    private func tab(_ index: Int) { tap(app.tabBars.buttons.element(boundBy: index)) }

    private func chooseNotification() {
        let field = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", text("Когда уведомить"))).firstMatch
        for _ in 0..<4 where !field.isHittable { app.swipeUp() }
        tap(field)
        let option = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", text("За 15"))).firstMatch
        if !option.waitForExistence(timeout: 3) { print(app.debugDescription) }
        tap(option, pause: 0.5)
    }

    private func tap(_ element: XCUIElement, pause: TimeInterval = 0.35) {
        if !element.exists && !element.waitForExistence(timeout: 5) { print(app.debugDescription) }
        XCTAssertTrue(element.exists, "missing \(element)")
        let point = normalized(element.frame)
        let isKey = element.elementType == .key
        let before = Date().timeIntervalSince1970
        element.tap()
        log(["kind": "tap", "x": point.x, "y": point.y, "before": before, "key": isKey])
        hold(pause)
    }

    /// Typing has no touch on the app window; the span is logged so the edit keeps it at normal speed.
    private func type(_ text: String, into field: XCUIElement) {
        if !field.exists { XCTAssertTrue(field.waitForExistence(timeout: 5)) }
        if !field.hasFocus { field.tap() }
        let point = normalized(field.frame)
        let before = Date().timeIntervalSince1970
        field.typeText(text)
        log(["kind": "type", "x": point.x, "y": point.y, "before": before])
    }

    private func drag(from: CGVector, to: CGVector) {
        let window = app.windows.firstMatch
        window.coordinate(withNormalizedOffset: from)
            .press(forDuration: 0.05, thenDragTo: window.coordinate(withNormalizedOffset: to), withVelocity: .slow, thenHoldForDuration: 0.1)
    }

    private func normalized(_ frame: CGRect) -> CGPoint {
        let screen = app.windows.firstMatch.frame
        return CGPoint(x: (frame.midX - screen.minX) / screen.width, y: (frame.midY - screen.minY) / screen.height)
    }

    private func log(_ fields: [String: Any]) {
        var payload = fields
        payload["scene"] = scene
        payload["t"] = Date().timeIntervalSince1970
        guard let data = try? JSONSerialization.data(withJSONObject: payload, options: [.sortedKeys]),
              let line = String(data: data, encoding: .utf8) else { return }
        print("PROMO_EVENT \(line)")
    }
}
