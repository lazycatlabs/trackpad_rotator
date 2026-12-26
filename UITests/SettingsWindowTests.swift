import XCTest

/// End-to-end: launches the app and drives the settings window.
/// `-uiTesting` gives the app a throwaway settings store, so these never touch the user's settings.
@MainActor
final class SettingsWindowTests: XCTestCase {
    private var app: XCUIApplication!

    override func setUp() async throws {
        continueAfterFailure = false
        app = XCUIApplication()
        app.launchArguments = ["-uiTesting"]
        app.launch()
    }

    override func tearDown() async throws {
        app.terminate()
    }

    // MARK: - Helpers

    private func element(_ id: String) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: id).firstMatch
    }

    private func isOn(_ id: String) -> Bool {
        (element(id).value as? Int) == 1
    }

    /// Waits for a toggle to settle, since its value can lag the click.
    private func expect(_ id: String, on: Bool, file: StaticString = #filePath, line: UInt = #line) {
        let settled = NSPredicate { _, _ in self.isOn(id) == on }
        let result = XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: settled, object: nil)], timeout: 3)
        XCTAssertEqual(result, .completed, "\(id) should be \(on ? "on" : "off")", file: file, line: line)
    }

    /// The menu bar icon isn't reachable from XCUITest (macOS hosts it outside the app),
    /// so with `-uiTesting` the app opens this window at launch.
    private func openSettings() {
        app.activate()
        XCTAssertTrue(element("main.tabs").waitForExistence(timeout: 5), "settings window")
    }

    /// Keeps a screenshot of the settings window in the test results.
    private func snapshot(_ name: String) {
        let shot = XCTAttachment(screenshot: app.windows.firstMatch.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
    }

    /// Picks a settings tab by its title.
    private func show(_ tab: String) {
        app.activate()
        element("main.tabs").radioButtons[tab].click()
    }

    /// Scrolls the open tab to its last setting.
    private func scrollToEnd() {
        app.windows.firstMatch.scrollViews.firstMatch.scroll(byDeltaX: 0, deltaY: -1000)
    }

    // MARK: - Tests

    func testEveryTabShowsItsSettings() {
        openSettings()
        let tabs: [(String, String)] = [
            ("Orientation", "orientation.rotation"), ("Gestures", "main.target"),
            ("System", "permissions.checkAgain"), ("About", "support.githubSponsors"),
        ]
        for (tab, control) in tabs {
            show(tab)
            XCTAssertTrue(element(control).waitForExistence(timeout: 3), "\(tab) tab shows \(control)")
            snapshot("tab-\(tab.lowercased())")
        }
    }

    func testEnabledToggleFlips() {
        openSettings()
        expect("main.enabled", on: false) // -uiTesting starts with remapping off
        element("main.enabled").click()
        expect("main.enabled", on: true)
        element("main.enabled").click()
        expect("main.enabled", on: false)
    }

    func testResetAxesClearsSwapAndInvert() {
        openSettings()
        show("Orientation")
        for id in ["orientation.swapXY", "orientation.invertX", "orientation.invertY"] {
            element(id).click()
            expect(id, on: true)
        }
        element("main.resetAxes").click()
        for id in ["orientation.swapXY", "orientation.invertX", "orientation.invertY"] {
            expect(id, on: false)
        }
    }

    func testScrollRemapGatesSwipeNavigation() {
        openSettings()
        show("Gestures")
        expect("apply.scroll", on: true)
        XCTAssertTrue(element("apply.swipeNavigation").isEnabled)
        element("apply.scroll").click()
        XCTAssertFalse(element("apply.swipeNavigation").isEnabled)
        element("apply.scroll").click()
        XCTAssertTrue(element("apply.swipeNavigation").isEnabled)
    }

    func testHapticsNeedAnEdgeSlider() {
        openSettings()
        show("Gestures")
        XCTAssertFalse(element("edgeSliders.haptics").isEnabled, "off while no trackpad has edge sliders")
        element("edgeSliders.builtIn").click()
        XCTAssertTrue(element("edgeSliders.haptics").isEnabled)
    }

    func testEdgeActionsCanBeChosen() {
        openSettings()
        show("Gestures")
        let shown = { (edge: String) in self.element("edgeSliders.\(edge)").value as? String }
        XCTAssertFalse(element("edgeSliders.top").isEnabled, "off while no trackpad has edge sliders")
        element("edgeSliders.external").click()
        XCTAssertEqual(["left", "right", "top", "bottom"].map(shown), ["Brightness", "Volume", "Off", "Off"])
        element("edgeSliders.top").click()
        app.menuItems["Volume"].firstMatch.click()
        XCTAssertEqual(shown("top"), "Volume")
        snapshot("edge-actions")
    }

    func testKeyboardBrightnessIsChosenAndKept() {
        openSettings()
        show("Gestures")
        element("edgeSliders.external").click()
        element("edgeSliders.top").click()
        app.menuItems["Keyboard brightness"].firstMatch.click()
        scrollToEnd() // the checkbox starts below the fold
        element("edgeSliders.fine").click()

        for relaunched in [false, true] {
            if relaunched {
                app.terminate()
                app.launchArguments = ["-uiTesting", "-keepSettings"]
                app.launch()
                openSettings()
                show("Gestures")
            }
            expect("edgeSliders.external", on: true)
            XCTAssertEqual(element("edgeSliders.top").value as? String, "Keyboard brightness", "relaunched: \(relaunched)")
            XCTAssertEqual(element("edgeSliders.left").value as? String, "Brightness", "the other edges stay as they were")
            expect("edgeSliders.fine", on: true)
        }
        scrollToEnd()
        snapshot("edge-keyboard-brightness")
    }

    func testCustomShortcutIsRecorded() {
        openSettings()
        show("Gestures")
        element("edgeSliders.external").click()
        XCTAssertFalse(element("edgeSliders.left.more").exists, "only for custom shortcuts")
        element("edgeSliders.left").click()
        app.menuItems["Custom shortcuts"].firstMatch.click()
        let more = element("edgeSliders.left.more")
        XCTAssertTrue(more.waitForExistence(timeout: 3))
        more.click()
        app.typeKey("k", modifierFlags: [.command, .shift])
        XCTAssertEqual(more.value as? String, "⇧⌘K")
        more.click()
        app.typeKey(.escape, modifierFlags: [])
        XCTAssertEqual(more.value as? String, "⇧⌘K", "Escape cancels")
        XCTAssertEqual(element("edgeSliders.left.less").value as? String, "Not set")
        snapshot("edge-custom-shortcuts")
    }

    func testOnlyEdgeSlidersTurnsOffRemapping() {
        openSettings()
        show("Gestures")
        XCTAssertFalse(element("edgeSliders.only").isEnabled, "needs a trackpad with edge sliders")
        element("edgeSliders.external").click()
        element("edgeSliders.only").click()
        expect("edgeSliders.only", on: true)
        XCTAssertFalse(element("apply.pointer").isEnabled)
        snapshot("edge-sliders-only")
        element("edgeSliders.external").click() // no sliders left, so remapping is back
        expect("edgeSliders.external", on: false)
        XCTAssertTrue(element("apply.pointer").isEnabled)
    }

    func testSpeedButtonsStepByHundredths() {
        openSettings()
        show("Orientation")
        let value = { self.element("speed.pointer.value").value as? String }
        let shown = { (v: Double) in "\(v.formatted(.number.precision(.fractionLength(0...2))))×" }
        XCTAssertEqual(value(), shown(1))
        element("speed.pointer.increase").click()
        XCTAssertEqual(value(), shown(1.01))
        element("speed.pointer.decrease").click()
        element("speed.pointer.decrease").click()
        XCTAssertEqual(value(), shown(0.99))
    }

    func testSupportListsEveryOption() {
        openSettings()
        show("About")
        for id in ["githubSponsors", "buyMeACoffee", "koFi", "paypal", "saweria", "github"] {
            XCTAssertTrue(element("support.\(id)").exists, id)
        }
    }

    func testWhatsNewSheetOpensAndCloses() {
        openSettings()
        show("About")
        element("about.whatsNew").click()
        let close = element("whatsNew.close")
        XCTAssertTrue(close.waitForExistence(timeout: 5))
        snapshot("whats-new")
        close.click()
        XCTAssertTrue(close.waitForNonExistence(timeout: 5))
    }
}
