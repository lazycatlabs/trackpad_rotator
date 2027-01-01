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
        XCTAssertTrue(eventually(within: 5) { shows(title) }, "tutorial should show \(title)", file: file, line: line)
    }

    private func shows(_ title: String) -> Bool {
        let current = element("tutorial.title")
        return current.exists && current.value as? String == title
    }

    /// Clicks a tutorial button that leads to the step called `title`.
    private func click(_ button: String, to title: String, file: StaticString = #filePath, line: UInt = #line) {
        click(element("tutorial.\(button)"), until: { shows(title) }, file: file, line: line)
    }

    /// Clicks a button that closes the tutorial.
    private func close(with button: String, file: StaticString = #filePath, line: UInt = #line) {
        click(element("tutorial.\(button)"), until: { !element("tutorial.title").exists }, file: file, line: line)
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

        click("next", to: "Allow access")
        XCTAssertTrue(element("permissions.checkAgain").exists)
        snapshot("tutorial-2-permissions")

        click("next", to: "Match your trackpad")
        click(element("orientation.rotation").radioButtons["90° ↻"], until: { app.staticTexts["Rotated 90° clockwise"].exists })
        snapshot("tutorial-3-orientation")

        click("back", to: "Allow access")
        app.typeKey(.return, modifierFlags: []) // Return goes on, step after step
        expectStep("Match your trackpad")
        app.typeKey(.return, modifierFlags: [])
        expectStep("You're all set")
        snapshot("tutorial-4-done")
        close(with: "done")

        app.terminate()
        launch("-keepSettings")
        XCTAssertTrue(element("main.tabs").waitForExistence(timeout: 5))
        XCTAssertFalse(element("tutorial.title").exists, "only on the first launch")
        XCTAssertTrue(app.staticTexts["Rotated 90° clockwise"].exists, "the orientation picked in the tutorial is kept")
    }

    func testSkippingCountsAsSeen() {
        launch("-firstLaunch")
        expectStep("Welcome to Trackpad Rotator")
        close(with: "skip")
        app.terminate()
        launch("-keepSettings")
        XCTAssertTrue(element("main.tabs").waitForExistence(timeout: 5))
        XCTAssertFalse(element("tutorial.title").exists)
    }

    /// Quits with ⌘Q. macOS's own "Quit & Reopen" after Input Monitoring is granted needs a manual check.
    func testQuittingHalfwayBringsTheTutorialBack() {
        launch("-firstLaunch")
        expectStep("Welcome to Trackpad Rotator")
        click("next", to: "Allow access")
        app.typeKey("q", modifierFlags: .command)
        XCTAssertTrue(app.wait(for: .notRunning, timeout: 5), "the tutorial doesn't block quitting")
        launch("-keepSettings")
        expectStep("Welcome to Trackpad Rotator")
    }

    func testTutorialReopensFromSettings() {
        launch() // an existing user: the tutorial doesn't open by itself
        XCTAssertTrue(element("main.tabs").waitForExistence(timeout: 5))
        XCTAssertFalse(element("tutorial.title").exists)
        click(element("main.tabs").radioButtons["About"], until: { element("about.tutorial").exists })
        for _ in 1...2 { // starts from the first step every time
            click(element("about.tutorial"), until: { shows("Welcome to Trackpad Rotator") })
            click("next", to: "Allow access")
            close(with: "skip")
        }
    }
}
