import XCTest

/// macOS now and then cancels a click during a test run: XCTest's "automation running" overlay (AutomationModeUI)
/// quits and relaunches, and a click that lands right then is pressed but does nothing, or leaves a stepper
/// counting as if it was never let go. So the tests check that a click did something and repeat it if not.
/// Each repeat shows up in the test log.
@MainActor
extension XCTestCase {
    /// Checks often, so a passing test doesn't wait: XCTest's own predicate waits look once a second.
    func eventually(within seconds: TimeInterval = 3, _ done: () -> Bool) -> Bool {
        let end = Date(timeIntervalSinceNow: seconds)
        while !done() {
            if Date() > end { return false }
            pause(0.05)
        }
        return true
    }

    func pause(_ seconds: TimeInterval) {
        RunLoop.current.run(until: Date(timeIntervalSinceNow: seconds))
    }

    /// Runs `action` until `done`, three times at most.
    func attempt(_ what: String, until done: () -> Bool, file: StaticString = #filePath, line: UInt = #line,
                 _ action: () -> Void) {
        for _ in 1...3 {
            action()
            if eventually(within: 2, done) { return }
            XCTContext.runActivity(named: "No effect: \(what)") { _ in }
        }
        XCTFail("no effect after 3 tries: \(what)", file: file, line: line)
    }

    func click(_ target: XCUIElement, until done: () -> Bool, file: StaticString = #filePath, line: UInt = #line) {
        attempt("click \(target)", until: done, file: file, line: line) { target.click() }
    }

    /// Opens a menu or pop-up button and clicks one of its items.
    func pick(_ title: String, in menu: XCUIElement, until done: () -> Bool, file: StaticString = #filePath, line: UInt = #line) {
        let item = menu.menuItems[title] // not the app's: the Window menu has a Zoom of its own
        attempt("pick \(title) in \(menu)", until: done, file: file, line: line) {
            if !item.exists { menu.click() }
            // A cancelled click didn't open the menu. The overlay can also close an open one, right up to the click, and
            // clicking the item or a coordinate of it would fail the test then: both look it up again. So this looks it
            // up once, which may fail, and clicks that place on the screen.
            if eventually(within: 1, { item.exists }), let frame = try? item.snapshot().frame { click(at: frame) }
        }
    }

    private func click(at frame: CGRect) {
        let window = XCUIApplication().windows.firstMatch, origin = window.frame.origin // the app itself has no place
        window.coordinate(withNormalizedOffset: .zero)
            .withOffset(CGVector(dx: frame.midX - origin.x, dy: frame.midY - origin.y)).click()
    }
}
