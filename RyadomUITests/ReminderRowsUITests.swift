import XCTest

/// Audit 3, item 2: a reminder row in «Напоминания». A tap opens its card, as on «Сегодня»; «Отложить» and «Удалить»
/// (with undo) are always in the swipe. With «Отмечать выполнение» a circle on the left marks it with one tap, the
/// leading swipe says «Выполнено», and the done ones fold into «Выполнено · N»; without it no circle and no «Выполнено».
/// Screenshots are kept for review.
final class ReminderRowsUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    private func launch(tracks: Bool, design: String = "confident", theme: String = "original",
                        size: String = "L") -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-ryadom-ui-testing", "-ryadom-ui-sample", "-ryadom-ui-overdue-event",
                               "-ryadom.reminderTracking", tracks ? "YES" : "NO",
                               "-AppleLanguages", "(ru)", "-AppleLocale", "ru_BY",
                               "-ryadom.design", design, "-ryadom.theme", theme,
                               "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategory\(size)"]
        app.launch()
        app.tabBars.buttons.element(boundBy: 2).tap()
        return app
    }

    private func reveal(_ element: XCUIElement, in app: XCUIApplication) {
        element.scrolledIntoView(in: app)
    }

    /// Opens the row's swipe and taps `button`. Right after a change the list may still be redrawing and close a
    /// swipe just opened, so it tries again.
    private func swipe(_ row: XCUIElement, to button: String, in app: XCUIApplication, _ look: String,
                       file: StaticString = #filePath, line: UInt = #line) {
        let target = app.buttons[button].firstMatch
        for _ in 0..<3 {
            reveal(row, in: app)
            row.swipeLeft()
            if target.waitForExistence(timeout: 2), target.isHittable {
                target.tap()
                return
            }
        }
        XCTFail("\(look): «\(button)» did not stay in the swipe", file: file, line: line)
    }

    private func row(_ id: String, _ title: String, in app: XCUIApplication) -> XCUIElement {
        app.buttons.matching(identifier: id).matching(NSPredicate(format: "label CONTAINS %@", title)).firstMatch
    }

    /// Off (the default): the row as before, no circle; a tap is the card; «Отложить» moves a past one ahead, «Удалить»
    /// comes back with «Отменить»; no «Выполнено» anywhere.
    func testWithoutMarkingRowsOpenTheCardAndSwipe() {
        for (design, theme, size) in [("confident", "original", "L"), ("calmBank", "midnight", "AccessibilityXXXL")] {
            let look = "\(design) \(theme) \(size)"
            let app = launch(tracks: false, design: design, theme: theme, size: size)
            let upcoming = app.buttons.matching(identifier: "calendar-event").firstMatch
            upcoming.shows(within: UIWait.launch, look)
            XCTAssertFalse(app.buttons["event-check"].exists, "\(look): no circle")
            let title = upcoming.label
            reveal(upcoming, in: app)
            keep(app, "off-rows-\(design)-\(theme)-\(size)")
            upcoming.tap()
            let card = app.staticTexts["event-card-title"]
            card.shows(look)
            XCTAssertTrue(title.contains(card.label), "\(look): its own card: \(card.label) in \(title)")
            XCTAssertFalse(app.textFields["event-title"].exists, "\(look): the card, not the form")
            app.buttons["close-event-card"].tap()
            card.goes(look)

            // No leading swipe here (a drag to the right is a tap, as on a shopping item): the trailing one has
            // «Отложить» and «Удалить» and no «Выполнено».
            reveal(upcoming, in: app)
            upcoming.swipeLeft()
            XCTAssertTrue(app.buttons["Отложить"].shows(look))
            XCTAssertTrue(app.buttons["Удалить"].exists, look)
            XCTAssertFalse(app.buttons["Выполнено"].exists, "\(look): nothing to mark")
            keep(app, "off-swipe-\(design)-\(theme)-\(size)")
            let heading = app.staticTexts["Предстоящие напоминания"]
            heading.tap()
            app.buttons["Отложить"].goes("\(look): the swipe closes")

            // «Отложить» on yesterday's one: an hour from now, so it is ahead again and «Прошедшие» is empty.
            let past = app.buttons["past-events-heading"]
            reveal(past, in: app)
            past.tap()
            let passed = row("past-event", "Оплатить кружок", in: app)
            passed.shows(look)
            reveal(passed, in: app)
            swipe(passed, to: "Отложить", in: app, look)
            app.buttons["postpone-hour"].firstMatch.shows(look)
            keep(app, "off-postpone-\(design)-\(theme)-\(size)")
            app.buttons["postpone-hour"].firstMatch.tap()
            past.goes("\(look): nothing past any more")
            let moved = row("calendar-event", "Оплатить кружок", in: app)
            moved.shows("\(look): ahead again")
            XCTAssertFalse(moved.label.contains("вчера"), "\(look): \(moved.label)")

            // «Удалить» with «Отменить», as in a list.
            swipe(moved, to: "Удалить", in: app, look)
            let undo = app.buttons["undo-deletion"]
            undo.shows(look)
            XCTAssertFalse(moved.exists, "\(look): deleted")
            keep(app, "off-deleted-\(design)-\(theme)-\(size)")
            undo.tap()
            moved.shows("\(look): back")
            app.terminate()
        }
    }

    /// On: a circle on the left; one tap marks yesterday's one done and folds it into «Выполнено · 1», a tap on its
    /// circle there brings it back; the leading swipe «Выполнено» marks an upcoming one.
    func testWithMarkingTheCircleAndTheDoneFold() {
        for (design, theme, size) in [("calmBank", "original", "L"), ("confident", "evening", "AccessibilityXXXL")] {
            let look = "\(design) \(theme) \(size)"
            let app = launch(tracks: true, design: design, theme: theme, size: size)
            let overdue = row("overdue-event", "Оплатить кружок", in: app)
            overdue.shows(within: UIWait.launch, look)
            let checks = app.buttons.matching(identifier: "event-check")
            XCTAssertTrue(checks.firstMatch.exists, "\(look): a circle")
            XCTAssertFalse(app.buttons["done-events-heading"].exists, "\(look): nothing done yet")
            reveal(overdue, in: app)
            keep(app, "on-rows-\(design)-\(theme)-\(size)")

            let check = checks.matching(NSPredicate(format: "label == %@", "Оплатить кружок")).firstMatch
            XCTAssertEqual(check.value as? String, "Не выполнено", look)
            check.tap()
            overdue.goes("\(look): one tap, done")
            XCTAssertFalse(app.descendants(matching: .any)["overdue-events-heading"].exists, look)
            let fold = app.buttons["done-events-heading"]
            reveal(fold, in: app)
            XCTAssertTrue(fold.label.contains("Выполнено"), "\(look): \(fold.label)")
            XCTAssertTrue(fold.label.contains("1"), "\(look): \(fold.label)")
            XCTAssertEqual(fold.value as? String, "Свёрнуто", look)
            XCTAssertFalse(app.buttons["done-event"].exists, "\(look): folded")
            fold.tap()
            let done = row("done-event", "Оплатить кружок", in: app)
            done.shows(look)
            reveal(done, in: app)
            XCTAssertTrue(done.label.contains("Выполнено"), "\(look): \(done.label)")
            keep(app, "on-done-\(design)-\(theme)-\(size)")
            // The circle again: not done, back in «Просрочено».
            XCTAssertEqual(check.value as? String, "Выполнено", look)
            check.tap()
            overdue.shows("\(look): not done again")
            XCTAssertFalse(fold.exists, "\(look): nothing done")

            // The leading swipe on an upcoming one.
            let upcoming = app.buttons.matching(identifier: "calendar-event").firstMatch
            reveal(upcoming, in: app)
            let title = upcoming.label
            upcoming.swipeRight()
            let swipeDone = app.buttons["Выполнено"]
            swipeDone.shows(look)
            keep(app, "on-swipe-\(design)-\(theme)-\(size)")
            swipeDone.tap()
            reveal(fold, in: app)
            fold.shows(look)
            XCTAssertTrue(fold.label.contains("1"), "\(look): \(fold.label)")
            if fold.value as? String == "Свёрнуто" { fold.tap() }
            let marked = app.buttons.matching(identifier: "done-event").firstMatch
            marked.shows(look)
            XCTAssertEqual(marked.label.components(separatedBy: ",").first, title.components(separatedBy: ",").first, look)
            // «Отложить» and «Удалить» are there for a done one too.
            reveal(marked, in: app)
            marked.swipeLeft()
            app.buttons["Отложить"].shows(look)
            XCTAssertTrue(app.buttons["Удалить"].exists, look)
            app.terminate()
        }
    }

    private func keep(_ app: XCUIApplication, _ name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
