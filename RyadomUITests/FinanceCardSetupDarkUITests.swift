import XCTest

/// Owner bug: «Настроить карточку» from a long press on the card had white rows in «Полночь» and «Вечер». The rows
/// are checked pixel by pixel next to their labels, with the theme's own card colour and with light card colours
/// («Мята», «Небо»), in both designs and at AX5. The same page from «Внешний вид» too. Screenshots are kept.
final class FinanceCardSetupDarkUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    private func launch(design: String, theme: String, tint: String, size: String) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-ryadom-ui-testing", "-ryadom-ui-sample", "-ryadom-ui-income", "-ryadom-ui-reset-card",
                               "-AppleLanguages", "(ru)", "-AppleLocale", "ru_BY",
                               "-ryadom.design", design, "-ryadom.theme", theme, "-ryadom.financeCardTint.\(design)", tint,
                               "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategory\(size)"]
        app.launch()
        return app
    }

    func testCardMenuSetupHasNoWhiteRowsInDarkThemes() {
        for (design, theme, tint, size) in [("confident", "midnight", "theme", "L"), ("confident", "midnight", "mint", "L"),
                                            ("calmBank", "midnight", "sky", "L"), ("calmBank", "evening", "theme", "L"),
                                            ("confident", "evening", "mint", "L"), ("calmBank", "evening", "peach", "AccessibilityXXXL"),
                                            ("confident", "midnight", "mint", "AccessibilityXXXL")] {
            let look = "\(design) \(theme) \(tint) \(size)"
            let app = launch(design: design, theme: theme, tint: tint, size: size)
            let card = app.descendants(matching: .any)["finance-overview-card"].firstMatch
            XCTAssertTrue(card.waitForExistence(timeout: UIWait.launch), look)
            let anchor = app.descendants(matching: .any)["finance-budget-remainder"].firstMatch
            (anchor.exists ? anchor : card).press(forDuration: 1.5)
            let customize = app.buttons["Настроить карточку"]
            XCTAssertTrue(customize.waitForExistence(timeout: 5), look)
            customize.tap()
            XCTAssertTrue(app.buttons["close-finance-card-setup"].waitForExistence(timeout: 5), look)
            sleep(1)
            keep(app, "setup-\(design)-\(theme)-\(tint)-\(size)")
            checkRows(app, look)
            app.terminate()
        }
    }

    func testAppearanceSetupHasNoWhiteRowsInDarkThemes() {
        for (design, theme) in [("confident", "midnight"), ("calmBank", "evening")] {
            let look = "\(design) \(theme)"
            let app = launch(design: design, theme: theme, tint: "mint", size: "L")
            app.buttons["open-settings"].tap()
            let appearance = app.buttons["open-appearance"]
            for _ in 0..<10 where !appearance.isHittable { app.swipeUp() }
            appearance.tap()
            let setup = app.buttons["open-finance-card-setup"]
            for _ in 0..<10 where !setup.isHittable { app.swipeUp() }
            keep(app, "appearance-\(design)-\(theme)")
            setup.tap()
            XCTAssertTrue(app.buttons["finance-headline-automatic"].waitForExistence(timeout: 5), look)
            sleep(1)
            keep(app, "appearance-setup-\(design)-\(theme)")
            checkRows(app, look)
            app.terminate()
        }
    }

    /// Scrolls through the rows and samples the row background just left of each switch and checkmark.
    private func checkRows(_ app: XCUIApplication, _ look: String) {
        let ids = ["finance-headline-automatic", "finance-headline-spent", "finance-line-spent", "finance-line-budget",
                   "finance-button-expense", "finance-card-reset"]
        var checked = Set<String>()
        // Short drags: at AX5 a swipe moved the sheet past the headline rows between two looks.
        let window = app.windows.firstMatch
        let from = window.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.7))
        let to = window.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.45))
        for step in 0..<30 {
            let shot = app.screenshot()
            let image = shot.image
            for id in ids where !checked.contains(id) {
                let row = app.descendants(matching: .any)[id].firstMatch
                guard row.exists, row.isHittable else { continue }
                let frame = row.frame
                guard frame.minY > 100, frame.maxY < window.frame.maxY - 90 else { continue }
                // Inside the row, past its label, before the switch or checkmark.
                let point = CGPoint(x: frame.maxX - 72, y: frame.minY + 4)
                let brightness = Self.brightness(of: image, at: point)
                XCTAssertLessThan(brightness, 0.5, "\(look): \(id) row is light (\(brightness)) at step \(step)")
                checked.insert(id)
            }
            if checked.count == ids.count { break }
            from.press(forDuration: 0.05, thenDragTo: to, withVelocity: .slow, thenHoldForDuration: 0.3)
        }
        XCTAssertGreaterThanOrEqual(checked.count, 4, "\(look): rows checked \(checked)")
        keep(app, "rows-end-\(look.replacingOccurrences(of: " ", with: "-"))")
    }

    private static func brightness(of image: UIImage, at point: CGPoint) -> CGFloat {
        guard let cg = image.cgImage else { return 1 }
        let scale = CGFloat(cg.width) / image.size.width
        let x = Int(point.x * scale), y = Int(point.y * scale)
        var pixel = [UInt8](repeating: 0, count: 4)
        guard let context = CGContext(data: &pixel, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4,
                                      space: CGColorSpaceCreateDeviceRGB(),
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return 1 }
        context.draw(cg, in: CGRect(x: -x, y: y - cg.height + 1, width: cg.width, height: cg.height))
        return (0.299 * CGFloat(pixel[0]) + 0.587 * CGFloat(pixel[1]) + 0.114 * CGFloat(pixel[2])) / 255
    }

    private func keep(_ app: XCUIApplication, _ name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
