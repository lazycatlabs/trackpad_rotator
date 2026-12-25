import XCTest

/// End-to-end: the tutorial on a new install, and reopening it from settings.
@MainActor
final class TutorialTests: XCTestCase {
    private var app: XCUIApplication!

    override func setUp() async throws {
        continueAfterFailure = false
        app = XCUIApplication()
    }

    override func tearDown() async throws {
        app.terminate()
    }

    // MARK: - Helpers

    private func launch(_ arguments: String...) {
        app.launchArguments = ["-uiTesting"] + arguments
        app.launch()
        app.activate()
    }

    private func element(_ id: String) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: id).firstMatch
    }

    private func expectStep(_ title: String, file: StaticString = #filePath, line: UInt = #line) {
        let shown = NSPredicate { _, _ in
            let current = self.element("tutorial.title")
            return current.exists && current.value as? String == title
        }
        let result = XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: shown, object: nil)], timeout: 5)
        XCTAssertEqual(result, .completed, "tutorial should show \(title)", file: file, line: line)
    }

    /// Keeps a screenshot of the tutorial in the test results.
    private func snapshot(_ name: String) {
        let shot = XCTAttachment(screenshot: app.windows["Tutorial"].screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
    }

    // MARK: - Tests

    func testNewInstallWalksThroughTheTutorialOnce() {
        launch("-firstLaunch")
        expectStep("Welcome to Trackpad Rotator")
        snapshot("tutorial-1-welcome")

        element("tutorial.next").click()
        expectStep("Allow access")
        XCTAssertTrue(element("permissions.checkAgain").exists)
        snapshot("tutorial-2-permissions")

        element("tutorial.next").click()
        expectStep("Match your trackpad")
        element("orientation.rotation").radioButtons["90° ↻"].click()
        XCTAssertTrue(app.staticTexts["Rotated 90° clockwise"].waitForExistence(timeout: 3))
        snapshot("tutorial-3-orientation")

        element("tutorial.back").click()
        expectStep("Allow access")
        app.typeKey(.return, modifierFlags: []) // Return goes on, step after step
        expectStep("Match your trackpad")
        app.typeKey(.return, modifierFlags: [])
        expectStep("You're all set")
        snapshot("tutorial-4-done")
        element("tutorial.done").click()
        XCTAssertTrue(element("tutorial.title").waitForNonExistence(timeout: 5))

        app.terminate()
        launch("-keepSettings")
        XCTAssertTrue(element("main.tabs").waitForExistence(timeout: 5))
        XCTAssertFalse(element("tutorial.title").exists, "only on the first launch")
        XCTAssertTrue(app.staticTexts["Rotated 90° clockwise"].exists, "the orientation picked in the tutorial is kept")
    }

    func testSkippingCountsAsSeen() {
        launch("-firstLaunch")
        expectStep("Welcome to Trackpad Rotator")
        element("tutorial.skip").click()
        XCTAssertTrue(element("tutorial.title").waitForNonExistence(timeout: 5))
        app.terminate()
        launch("-keepSettings")
        XCTAssertTrue(element("main.tabs").waitForExistence(timeout: 5))
        XCTAssertFalse(element("tutorial.title").exists)
    }

    /// Quits with ⌘Q. macOS's own "Quit & Reopen" after Input Monitoring is granted needs a manual check.
    func testQuittingHalfwayBringsTheTutorialBack() {
        launch("-firstLaunch")
        expectStep("Welcome to Trackpad Rotator")
        element("tutorial.next").click()
        expectStep("Allow access")
        app.typeKey("q", modifierFlags: .command)
        XCTAssertTrue(app.wait(for: .notRunning, timeout: 5), "the tutorial doesn't block quitting")
        launch("-keepSettings")
        expectStep("Welcome to Trackpad Rotator")
    }

    func testTutorialReopensFromSettings() {
        launch() // an existing user: the tutorial doesn't open by itself
        XCTAssertTrue(element("main.tabs").waitForExistence(timeout: 5))
        XCTAssertFalse(element("tutorial.title").exists)
        element("main.tabs").radioButtons["About"].click()
        for _ in 1...2 { // starts from the first step every time
            element("about.tutorial").click()
            expectStep("Welcome to Trackpad Rotator")
            element("tutorial.next").click()
            expectStep("Allow access")
            element("tutorial.skip").click()
            XCTAssertTrue(element("tutorial.title").waitForNonExistence(timeout: 5))
        }
    }
}
