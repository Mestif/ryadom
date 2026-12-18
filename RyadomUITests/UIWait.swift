import XCTest

/// How long UI tests wait, in one place. An element that does not come fails the test in seconds, not minutes:
/// `waitForExistence` returns as soon as the element is there, so a longer limit costs time only when it is missing.
enum UIWait {
    /// After a tap or a swipe: a sheet, a screen, a row, a banner.
    static let step: TimeInterval = 5
    /// The first screen after a launch. With two simulators running side by side a cold launch is slower than a
    /// step, but never near a minute.
    static let launch: TimeInterval = 15
}

extension XCUIElement {
    /// Waits up to `timeout` for the element to exist, and records a failure naming it if it does not come.
    @discardableResult
    func shows(within timeout: TimeInterval = UIWait.step, _ message: @autoclosure () -> String = "",
               file: StaticString = #filePath, line: UInt = #line) -> Bool {
        let found = waitForExistence(timeout: timeout)
        if !found {
            XCTFail("«\(identifier.isEmpty ? label : identifier)» did not show in \(Int(timeout)) s. \(message())",
                    file: file, line: line)
        }
        return found
    }

    /// Waits up to `timeout` for the element to go, and records a failure naming it if it stays.
    @discardableResult
    func goes(within timeout: TimeInterval = UIWait.step, _ message: @autoclosure () -> String = "",
              file: StaticString = #filePath, line: UInt = #line) -> Bool {
        let gone = waitForNonExistence(timeout: timeout)
        if !gone {
            XCTFail("«\(identifier.isEmpty ? label : identifier)» stayed for \(Int(timeout)) s. \(message())",
                    file: file, line: line)
        }
        return gone
    }
}

extension XCUIElement {
    /// Scrolls until the element's centre — where a tap or a swipe lands — is on screen between the navigation bar and
    /// the floating tab bar: a list runs under both, so a row behind a bar counts as hittable while the touch lands on
    /// the bar. Scrolls up for an element below, down for one already scrolled past.
    func scrolledIntoView(in app: XCUIApplication, swipes: Int = 10) {
        let tabBar = app.tabBars.firstMatch
        let navigationBar = app.navigationBars.firstMatch
        for _ in 0..<swipes {
            guard exists else { app.swipeUp(velocity: .slow); continue }
            let top = navigationBar.exists ? navigationBar.frame.maxY : app.windows.firstMatch.frame.minY
            let bottom = tabBar.exists ? tabBar.frame.minY : app.windows.firstMatch.frame.maxY
            let middle = frame.midY
            if isHittable, middle > top + 24, middle < bottom - 24 { return }
            if middle <= top + 24 { app.swipeDown(velocity: .slow) } else { app.swipeUp(velocity: .slow) }
        }
    }
}
