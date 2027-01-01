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
        XCTAssertTrue(eventually { isOn(id) == on }, "\(id) should be \(on ? "on" : "off")", file: file, line: line)
    }

    /// Clicks a toggle.
    private func flip(_ id: String, file: StaticString = #filePath, line: UInt = #line) {
        let before = isOn(id)
        click(reveal(id), until: { isOn(id) != before }, file: file, line: line)
    }

    /// Picks one segment of a segmented control.
    private func select(_ segment: String, in id: String, file: StaticString = #filePath, line: UInt = #line) {
        let button = element(id).radioButtons[segment]
        click(button, until: { button.value as? Int == 1 }, file: file, line: line)
    }

    /// The menu bar icon isn't reachable from XCUITest (macOS hosts it outside the app),
    /// so with `-uiTesting` the app opens this window at launch.
    private func openSettings() {
        app.activate()
        XCTAssertTrue(element("main.tabs").waitForExistence(timeout: 5), "settings window")
    }

    /// Quits and opens the app again with what it saved, on the Gestures tab.
    private func relaunch(_ arguments: String...) {
        app.terminate()
        app.launchArguments = ["-uiTesting"] + arguments
        app.launch()
        openSettings()
        show("Gestures")
    }

    /// Shows one trackpad's edge slider settings: "Built‑in trackpad" or "Magic Trackpad".
    private func showEdgeSliders(of trackpad: String) {
        select(trackpad, in: "edgeSliders.device")
    }

    /// Checks the edge slider settings of the trackpad shown. `edges` is left, right, top and bottom.
    private func expectEdgeSliders(_ edges: [String], fine: Bool, haptics: Bool,
                                   file: StaticString = #filePath, line: UInt = #line) {
        expect("edgeSliders.fine", on: fine, file: file, line: line)
        expect("edgeSliders.haptics", on: haptics, file: file, line: line)
        let shown = ["left", "right", "top", "bottom"].map { element("edgeSliders.\($0)").value as? String }
        XCTAssertEqual(shown, edges, file: file, line: line)
    }

    /// Picks an edge's action, or the haptic strength. Or a corner's action, in `cornerTaps`.
    private func choose(_ title: String, for setting: String, in section: String = "edgeSliders") {
        let picker = reveal("\(section).\(setting)")
        pick(title, in: picker, until: { picker.value as? String == title })
    }

    /// Scrolls to a control: XCUITest doesn't always scroll to a row just below the fold, and clicks the window's edge instead.
    @discardableResult
    private func reveal(_ id: String) -> XCUIElement {
        let target = element(id), scroll = app.scrollViews.containing(.any, identifier: id).firstMatch
        if scroll.exists, !scroll.frame.contains(target.frame) { // "Enabled" isn't in a scroll view
            scroll.scroll(byDeltaX: 0, deltaY: scroll.frame.midY - target.frame.midY)
        }
        return target
    }

    /// Shows one trackpad's corners and checks their actions: top left, top right, bottom left and bottom right.
    private func expectCorners(_ actions: [String], of trackpad: String, file: StaticString = #filePath, line: UInt = #line) {
        reveal("cornerTaps.device")
        select(trackpad, in: "cornerTaps.device", file: file, line: line)
        let shown = { ["topLeft", "topRight", "bottomLeft", "bottomRight"].map { self.element("cornerTaps.\($0)").value as? String } }
        _ = eventually { shown() == actions }
        XCTAssertEqual(shown(), actions, trackpad, file: file, line: line)
    }

    /// Records ⇧⌘K.
    private func record(in recorder: XCUIElement) {
        attempt("record a shortcut", until: { recorder.value as? String == "⇧⌘K" }) {
            recorder.click()
            app.typeKey("k", modifierFlags: [.command, .shift])
        }
    }

    /// Clicks an edge's width up (positive) or down by 1 mm at a time.
    ///
    /// A stepper that missed a click's mouse-up keeps counting until the end of its range, and then ignores clicks.
    /// Only showing it afresh stops that.
    private func stepWidth(of edge: String, by steps: Int) {
        let stepper = element("edgeSliders.\(edge).width"), value = element("edgeSliders.\(edge).width.value")
        let range = 4...20
        let width = { Int((value.value as? String)?.split(separator: " ").first ?? "") ?? 0 }
        let press = { (up: Bool) in (up ? stepper.incrementArrows : stepper.decrementArrows).firstMatch.click() }
        let showAfresh = { self.show("Orientation"); self.show("Gestures") }
        var target = width()
        let settle = {
            for _ in 1...3 where !self.eventually(within: 1, { width() == target }) {
                XCTAssertTrue(range.contains(width()), "\(width()) mm is outside the range")
                XCTContext.runActivity(named: "Width of \(edge) is \(width()) mm instead of \(target)") { _ in }
                showAfresh()
                for _ in range where width() != target {
                    let before = width()
                    press(before < target)
                    if !self.eventually(within: 1, { width() != before }) { break }
                }
            }
            XCTAssertTrue(self.eventually(within: 1, { width() == target }), "\(width()) mm instead of \(target)")
        }
        for _ in 0..<abs(steps) {
            target = min(max(target + steps.signum(), range.lowerBound), range.upperBound)
            press(steps > 0)
            settle()
        }
        pause(0.8) // a stepper that is still counting has moved on by now, except at the end of its range
        if target == range.lowerBound || target == range.upperBound { showAfresh() }
        settle()
    }

    /// Checks the widths of the trackpad shown. `widths` is left, right, top and bottom.
    private func expectWidths(_ widths: [String], file: StaticString = #filePath, line: UInt = #line) {
        let shown = { ["left", "right", "top", "bottom"].map { self.element("edgeSliders.\($0).width.value").value as? String } }
        _ = eventually { shown() == widths }
        XCTAssertEqual(shown(), widths, file: file, line: line)
    }

    /// Clicks an edge of the right pad in the touch preview, which opens that edge's settings.
    private func openInPreview(_ edge: String) {
        let action = element("preview.settings.\(edge)")
        if action.exists { return } // another click on the same edge closes them
        click(element("preview.target.\(edge)"), until: { action.exists })
    }

    /// Closes an edge's settings opened from the touch preview.
    private func closeInPreview() {
        let toggle = element("preview.settings.on")
        attempt("close the edge's settings", until: { !toggle.exists }) { app.typeKey(.escape, modifierFlags: []) }
    }

    /// Picks an edge's action in the settings opened from the touch preview.
    private func chooseInPreview(_ title: String, for edge: String) {
        openInPreview(edge)
        let picker = element("preview.settings.\(edge)")
        pick(title, in: picker, until: { picker.value as? String == title })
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
        select(tab, in: "main.tabs")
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
        flip("main.enabled")
        expect("main.enabled", on: true)
        flip("main.enabled")
        expect("main.enabled", on: false)
    }

    func testResetAxesClearsSwapAndInvert() {
        openSettings()
        show("Orientation")
        for id in ["orientation.swapXY", "orientation.invertX", "orientation.invertY"] {
            flip(id)
            expect(id, on: true)
        }
        click(element("main.resetAxes"), until: { !isOn("orientation.swapXY") })
        for id in ["orientation.swapXY", "orientation.invertX", "orientation.invertY"] {
            expect(id, on: false)
        }
    }

    func testScrollRemapGatesSwipeNavigation() {
        openSettings()
        show("Gestures")
        expect("apply.scroll", on: true)
        XCTAssertTrue(element("apply.swipeNavigation").isEnabled)
        flip("apply.scroll")
        XCTAssertFalse(element("apply.swipeNavigation").isEnabled)
        flip("apply.scroll")
        XCTAssertTrue(element("apply.swipeNavigation").isEnabled)
    }

    func testHapticsNeedAnEdgeSlider() {
        openSettings()
        show("Gestures")
        XCTAssertFalse(element("edgeSliders.haptics").isEnabled, "off while no trackpad has edge sliders")
        flip("edgeSliders.builtIn")
        XCTAssertTrue(element("edgeSliders.haptics").isEnabled)
        XCTAssertTrue(element("edgeSliders.hapticStrength").isEnabled)
        flip("edgeSliders.haptics")
        XCTAssertFalse(element("edgeSliders.hapticStrength").isEnabled, "there's no haptic feedback to set")
    }

    func testEachTrackpadHasItsOwnHapticStrength() {
        openSettings()
        show("Gestures")
        let strength = { self.element("edgeSliders.hapticStrength").value as? String }
        flip("edgeSliders.external")
        XCTAssertEqual(strength(), "Strong")
        choose("Light", for: "hapticStrength")
        snapshot("edge-haptic-strength")

        for relaunched in [false, true] {
            if relaunched { relaunch("-keepSettings") }
            showEdgeSliders(of: "Magic Trackpad")
            XCTAssertEqual(strength(), "Light")
            showEdgeSliders(of: "Built‑in trackpad")
            XCTAssertEqual(strength(), "Strong", "the strength is the other trackpad's")
        }
    }

    func testEdgeActionsCanBeChosen() {
        openSettings()
        show("Gestures")
        let shown = { (edge: String) in self.element("edgeSliders.\(edge)").value as? String }
        XCTAssertFalse(element("edgeSliders.top").isEnabled, "off while no trackpad has edge sliders")
        flip("edgeSliders.external")
        XCTAssertEqual(["left", "right", "top", "bottom"].map(shown), ["Brightness", "Volume", "Off", "Off"])
        choose("Volume", for: "top")
        XCTAssertEqual(shown("top"), "Volume")
        snapshot("edge-actions")
    }

    func testKeyboardBrightnessIsChosenAndKept() {
        openSettings()
        show("Gestures")
        flip("edgeSliders.external")
        choose("Keyboard brightness", for: "top")
        flip("edgeSliders.fine")

        for relaunched in [false, true] {
            if relaunched { relaunch("-keepSettings") }
            showEdgeSliders(of: "Magic Trackpad")
            expectEdgeSliders(["Brightness", "Volume", "Keyboard brightness", "Off"], fine: true, haptics: true)
        }
        snapshot("edge-keyboard-brightness")
    }

    func testMicrophoneLevelIsChosenAndKept() {
        openSettings()
        show("Gestures")
        flip("edgeSliders.external")
        choose("Microphone level", for: "bottom")
        flip("edgeSliders.fine")

        for relaunched in [false, true] {
            if relaunched { relaunch("-keepSettings") }
            showEdgeSliders(of: "Magic Trackpad")
            expectEdgeSliders(["Brightness", "Volume", "Off", "Microphone level"], fine: true, haptics: true)
        }
        snapshot("edge-microphone-level")
    }

    func testMicrophoneWithoutALevelIsExplained() {
        relaunch("-noMicrophoneLevel") // stands in for such a microphone
        let caption = element("edgeSliders.noMicrophoneLevel")
        flip("edgeSliders.external")
        XCTAssertFalse(caption.exists, "no edge changes the microphone's level")
        choose("Microphone level", for: "top")
        XCTAssertTrue(caption.waitForExistence(timeout: 3))
        snapshot("edge-microphone-without-level")
        showEdgeSliders(of: "Built‑in trackpad")
        XCTAssertTrue(caption.waitForNonExistence(timeout: 3), "the action is the other trackpad's")
        showEdgeSliders(of: "Magic Trackpad")
        XCTAssertTrue(caption.waitForExistence(timeout: 3))
        choose("Off", for: "top")
        XCTAssertTrue(caption.waitForNonExistence(timeout: 3))
    }

    func testSwitchingAppsIsChosenAndKept() {
        openSettings()
        show("Gestures")
        flip("edgeSliders.external")
        choose("Switch apps", for: "bottom")

        for relaunched in [false, true] {
            if relaunched { relaunch("-keepSettings") }
            showEdgeSliders(of: "Magic Trackpad")
            expectEdgeSliders(["Brightness", "Volume", "Off", "Switch apps"], fine: false, haptics: true)
            showEdgeSliders(of: "Built‑in trackpad")
            XCTAssertEqual(element("edgeSliders.bottom").value as? String, "Off", "the action is the other trackpad's")
        }
        showEdgeSliders(of: "Magic Trackpad")
        snapshot("edge-switch-apps")
    }

    func testCustomShortcutIsRecorded() {
        openSettings()
        show("Gestures")
        flip("edgeSliders.external")
        XCTAssertFalse(element("edgeSliders.left.more").exists, "only for custom shortcuts")
        choose("Custom shortcuts", for: "left")
        let more = element("edgeSliders.left.more")
        XCTAssertTrue(more.waitForExistence(timeout: 3))
        record(in: more)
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
        flip("edgeSliders.external")
        flip("edgeSliders.only")
        expect("edgeSliders.only", on: true)
        XCTAssertFalse(element("apply.pointer").isEnabled)
        snapshot("edge-sliders-only")
        flip("edgeSliders.external") // no sliders left, so remapping is back
        expect("edgeSliders.external", on: false)
        XCTAssertTrue(element("apply.pointer").isEnabled)
    }

    func testEachTrackpadHasItsOwnEdgeSliders() {
        openSettings()
        show("Gestures")
        flip("edgeSliders.builtIn")
        XCTAssertTrue(element("edgeSliders.left").isEnabled, "turning a trackpad on shows its settings")
        choose("Switch tabs", for: "top")
        flip("edgeSliders.fine")

        showEdgeSliders(of: "Magic Trackpad")
        XCTAssertFalse(element("edgeSliders.left").isEnabled, "this trackpad is still off")
        flip("edgeSliders.external")
        XCTAssertTrue(element("edgeSliders.left").isEnabled)
        choose("Zoom", for: "left")
        choose("Custom shortcuts", for: "bottom")
        record(in: element("edgeSliders.bottom.more"))
        flip("edgeSliders.haptics")

        for relaunched in [false, true] {
            if relaunched { relaunch("-keepSettings") }
            expect("edgeSliders.builtIn", on: true)
            expect("edgeSliders.external", on: true)
            showEdgeSliders(of: "Built‑in trackpad")
            expectEdgeSliders(["Brightness", "Volume", "Switch tabs", "Off"], fine: true, haptics: true)
            XCTAssertFalse(element("edgeSliders.bottom.more").exists, "the shortcut is the other trackpad's")
            snapshot("edge-sliders-built-in")
            showEdgeSliders(of: "Magic Trackpad")
            expectEdgeSliders(["Zoom", "Volume", "Off", "Custom shortcuts"], fine: false, haptics: false)
            XCTAssertEqual(element("edgeSliders.bottom.more").value as? String, "⇧⌘K")
            snapshot("edge-sliders-magic-trackpad")
        }
    }

    func testEachEdgeHasItsOwnWidth() {
        openSettings()
        show("Gestures")
        for trackpad in ["Built‑in trackpad", "Magic Trackpad"] {
            showEdgeSliders(of: trackpad)
            expectWidths(["8 mm", "8 mm", "8 mm", "8 mm"])
            XCTAssertFalse(element("edgeSliders.left.width").isEnabled, "this trackpad is off")
        }
        flip("edgeSliders.external")
        XCTAssertTrue(element("edgeSliders.left.width").isEnabled)
        XCTAssertFalse(element("edgeSliders.top.width").isEnabled, "this edge is off")
        stepWidth(of: "left", by: 13)
        stepWidth(of: "right", by: -5)
        expectWidths(["20 mm", "4 mm", "8 mm", "8 mm"]) // one click past each end does nothing

        showEdgeSliders(of: "Built‑in trackpad")
        expectWidths(["8 mm", "8 mm", "8 mm", "8 mm"])
        flip("edgeSliders.builtIn")
        choose("Zoom", for: "bottom")
        stepWidth(of: "bottom", by: 2)

        for relaunched in [false, true] {
            if relaunched { relaunch("-keepSettings") }
            showEdgeSliders(of: "Magic Trackpad")
            expectWidths(["20 mm", "4 mm", "8 mm", "8 mm"])
            snapshot("edge-widths-magic-trackpad")
            showEdgeSliders(of: "Built‑in trackpad")
            expectWidths(["8 mm", "8 mm", "8 mm", "10 mm"])
            snapshot("edge-widths-built-in")
        }
    }

    func testEachEdgeHasItsOwnSpeedAndDirection() {
        openSettings()
        show("Gestures")
        let options = { (edge: String) in self.element("edgeSliders.\(edge).options") }
        let pick = { (item: String, edge: String) in
            let menu = options(edge), before = menu.value as? String
            self.pick(item, in: menu, until: { menu.value as? String != before })
        }
        XCTAssertFalse(options("left").isEnabled, "this trackpad is off")
        flip("edgeSliders.external")
        XCTAssertFalse(options("bottom").isEnabled, "this edge is off")
        choose("Seek in video", for: "bottom")
        pick("Fast", "bottom")
        pick("Reverse direction", "bottom")
        pick("Slow", "left")
        click(options("left"), until: { options("left").menuItems["edgeSliders.left.options.reversed"].exists })
        snapshot("edge-options-menu")
        app.typeKey(.escape, modifierFlags: [])
        choose("Custom shortcuts", for: "top")
        click(options("top"), until: { options("top").menuItems["edgeSliders.top.options.speed"].exists })
        XCTAssertFalse(options("top").menuItems["edgeSliders.top.options.reversed"].exists, "each direction has its own shortcut")
        app.typeKey(.escape, modifierFlags: [])

        for relaunched in [false, true] {
            if relaunched { relaunch("-keepSettings") }
            showEdgeSliders(of: "Magic Trackpad")
            expectEdgeSliders(["Brightness", "Volume", "Custom shortcuts", "Seek in video"], fine: false, haptics: true)
            XCTAssertEqual(["left", "right", "top", "bottom"].map { options($0).value as? String },
                           ["Slow", "Normal", "Normal", "Fast, reversed"])
            snapshot("edge-speed-and-direction")
            showEdgeSliders(of: "Built‑in trackpad")
            XCTAssertEqual(options("left").value as? String, "Normal", "the speed is the other trackpad's")
        }
    }

    func testAnAppCanHaveItsOwnEdges() {
        openSettings()
        show("Gestures")
        let shownApp = { self.element("edgeSliders.app").value as? String }
        let add = element("edgeSliders.app.add"), remove = element("edgeSliders.app.remove")
        let normal = ["Brightness", "Volume", "Zoom", "Off"], finder = ["Brightness", "Volume", "Undo / redo", "Seek in video"]
        XCTAssertFalse(add.isEnabled, "this trackpad is off")
        flip("edgeSliders.external")
        choose("Zoom", for: "top")
        XCTAssertEqual(shownApp(), "All apps")
        XCTAssertFalse(remove.isEnabled, "there's no app to remove")

        pick("Finder", in: add, until: { shownApp() == "Finder" })
        expectEdgeSliders(normal, fine: false, haptics: true) // starts as a copy
        choose("Undo / redo", for: "top")
        chooseInPreview("Seek in video", for: "bottom") // the edges shown are the app's, so a click there sets those
        closeInPreview()
        XCTAssertTrue(element("preview.bottom").waitForExistence(timeout: 3), "the preview shows the app's edges")
        snapshot("edge-app-profile")

        for relaunched in [false, true] {
            if relaunched { relaunch("-keepSettings") }
            showEdgeSliders(of: "Magic Trackpad")
            choose("Finder", for: "app")
            expectEdgeSliders(finder, fine: false, haptics: true)
            choose("All apps", for: "app")
            expectEdgeSliders(normal, fine: false, haptics: true)
            XCTAssertTrue(element("preview.bottom").waitForNonExistence(timeout: 3), "off in the normal edges")
            choose("Finder", for: "app")
            showEdgeSliders(of: "Built‑in trackpad")
            XCTAssertEqual(shownApp(), "All apps", "the app is the other trackpad's")
            expectEdgeSliders(["Brightness", "Volume", "Off", "Off"], fine: false, haptics: true)
        }

        showEdgeSliders(of: "Magic Trackpad")
        XCTAssertEqual(shownApp(), "Finder")
        click(remove, until: { shownApp() == "All apps" })
        for relaunched in [false, true] {
            if relaunched { relaunch("-keepSettings") }
            showEdgeSliders(of: "Magic Trackpad")
            expectEdgeSliders(normal, fine: false, haptics: true)
            let picker = element("edgeSliders.app")
            click(picker, until: { picker.menuItems["All apps"].exists })
            XCTAssertFalse(picker.menuItems["Finder"].exists, "removed")
            app.typeKey(.escape, modifierFlags: [])
        }
    }

    func testAppsOpenedLaterCanBeAdded() throws {
        try XCTSkipUnless(NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.Chess").isEmpty,
                          "Chess is open already, and the test would quit it")
        openSettings()
        show("Gestures")
        flip("edgeSliders.external")
        let add = element("edgeSliders.app.add"), chess = XCUIApplication(bundleIdentifier: "com.apple.Chess")
        click(add, until: { add.menuItems["Finder"].exists })
        XCTAssertFalse(add.menuItems["Chess"].exists, "not running yet")
        app.typeKey(.escape, modifierFlags: [])
        addTeardownBlock { @MainActor in chess.terminate() }
        chess.launch()
        app.activate()
        pick("Chess", in: add, until: { self.element("edgeSliders.app").value as? String == "Chess" })
    }

    func testAnAppThatIsNotRunningCanBeChosen() {
        openSettings()
        show("Gestures")
        flip("edgeSliders.external")
        let choose = app.buttons["Choose"]
        pick("Choose an app…", in: element("edgeSliders.app.add"), until: { choose.exists })
        app.typeKey("g", modifierFlags: [.command, .shift])
        pause(1)
        app.typeText("/System/Applications/Chess.app\r")
        pause(1)
        click(choose, until: { element("edgeSliders.app").value as? String == "Chess" })
        expectEdgeSliders(["Brightness", "Volume", "Off", "Off"], fine: false, haptics: true)
    }

    func testPreviewShowsTheEdgeAreasToScale() {
        openSettings()
        show("Gestures")
        let left = element("preview.left"), right = element("preview.right")
        XCTAssertFalse(left.exists, "no trackpad has edge sliders")
        flip("edgeSliders.external")
        XCTAssertTrue(left.waitForExistence(timeout: 3))
        XCTAssertFalse(element("preview.top").exists, "this edge is off")
        XCTAssertEqual(left.frame.width, right.frame.width, accuracy: 1)

        stepWidth(of: "left", by: 8)
        XCTAssertEqual(left.label, "Left edge area, 16 mm")
        XCTAssertEqual(left.frame.width, right.frame.width * 2, accuracy: 1.5)
        XCTAssertGreaterThan(left.frame.height, left.frame.width, "a strip along the side")
        choose("Volume", for: "top")
        XCTAssertTrue(element("preview.top").waitForExistence(timeout: 3))
        snapshot("edge-area-preview")

        show("Orientation")
        XCTAssertTrue(left.waitForNonExistence(timeout: 3), "only next to the edge slider settings")
        show("Gestures")
        showEdgeSliders(of: "Built‑in trackpad")
        XCTAssertTrue(left.waitForNonExistence(timeout: 3), "this trackpad is off")
    }

    func testEachTrackpadHasItsOwnCorners() {
        openSettings()
        show("Gestures")
        let allOff = ["Off", "Off", "Off", "Off"]
        expectCorners(allOff, of: "Built‑in trackpad")
        expectCorners(allOff, of: "Magic Trackpad")
        choose("Mute", for: "topLeft", in: "cornerTaps")
        choose("Press a shortcut", for: "topRight", in: "cornerTaps")
        choose("Play / pause", for: "bottomRight", in: "cornerTaps")
        record(in: reveal("cornerTaps.topRight.shortcut"))

        for relaunched in [false, true] {
            if relaunched { relaunch("-keepSettings") }
            expectCorners(["Mute", "Press a shortcut", "Off", "Play / pause"], of: "Magic Trackpad")
            XCTAssertEqual(element("cornerTaps.topRight.shortcut").value as? String, "⇧⌘K")
            reveal("cornerTaps.bottomRight")
            snapshot("corner-taps")
            expectCorners(allOff, of: "Built‑in trackpad")
            XCTAssertFalse(element("cornerTaps.topRight.shortcut").exists, "the shortcut is the other trackpad's")
        }
    }

    func testPreviewShowsTheCornerAreas() {
        openSettings()
        show("Gestures")
        expectCorners(["Off", "Off", "Off", "Off"], of: "Magic Trackpad")
        let bottomLeft = element("preview.bottomLeft"), topRight = element("preview.topRight")
        XCTAssertFalse(bottomLeft.exists, "this corner is off")
        choose("Mute", for: "bottomLeft", in: "cornerTaps")
        XCTAssertTrue(bottomLeft.waitForExistence(timeout: 3))
        XCTAssertFalse(topRight.exists, "this corner is off")
        XCTAssertEqual(bottomLeft.label, "Bottom left corner area, 15 mm")
        XCTAssertEqual(bottomLeft.frame.width, bottomLeft.frame.height, accuracy: 1)
        choose("Play / pause", for: "topRight", in: "cornerTaps")
        XCTAssertTrue(topRight.waitForExistence(timeout: 3))
        XCTAssertLessThan(bottomLeft.frame.maxX, topRight.frame.minX)
        XCTAssertGreaterThan(bottomLeft.frame.minY, topRight.frame.maxY)
        snapshot("corner-area-preview")

        expectCorners(["Off", "Off", "Off", "Off"], of: "Built‑in trackpad")
        XCTAssertTrue(bottomLeft.waitForNonExistence(timeout: 3), "the corner is the other trackpad's")
        expectCorners(["Off", "Play / pause", "Mute", "Off"], of: "Magic Trackpad")
        XCTAssertTrue(bottomLeft.waitForExistence(timeout: 3))
        show("Orientation")
        XCTAssertTrue(bottomLeft.waitForNonExistence(timeout: 3), "only next to the corner settings")
    }

    func testCornerOpensTheAppChosen() {
        openSettings()
        show("Gestures")
        expectCorners(["Off", "Off", "Off", "Off"], of: "Built‑in trackpad")
        choose("Open an app", for: "bottomLeft", in: "cornerTaps")
        let button = reveal("cornerTaps.bottomLeft.app"), panel = app.windows["open-panel"]
        XCTAssertEqual(button.value as? String, "Not set")
        click(button, until: { panel.exists })
        button.click()
        XCTAssertTrue(eventually { app.windows.matching(identifier: "open-panel").count == 1 }, "a second click doesn't stack another one")
        app.typeKey(.escape, modifierFlags: [])
        XCTAssertTrue(panel.waitForNonExistence(timeout: 3))
        XCTAssertEqual(button.value as? String, "Not set", "Escape cancels")

        click(button, until: { panel.exists })
        let open = panel.buttons["OKButton"]
        attempt("pick Calculator", until: { open.isEnabled }) {
            app.typeKey("g", modifierFlags: [.command, .shift]) // asks for a path
            pause(1) // while its sheet slides in
            app.typeText("/System/Applications/Calculator.app\n")
        }
        select("Magic Trackpad", in: "cornerTaps.device") // the app is still for the trackpad it was asked for
        click(open, until: { !panel.exists })
        for relaunched in [false, true] {
            if relaunched { relaunch("-keepSettings") }
            expectCorners(["Off", "Off", "Open an app", "Off"], of: "Built‑in trackpad")
            XCTAssertEqual(element("cornerTaps.bottomLeft.app").value as? String, "Calculator")
            reveal("cornerTaps.bottomRight")
            snapshot("corner-open-app")
            expectCorners(["Off", "Off", "Off", "Off"], of: "Magic Trackpad")
        }
    }

    func testClickingAnEdgeInThePreviewSetsItUp() {
        openSettings()
        show("Gestures")
        let edges = ["left", "right", "top", "bottom"]
        let clickable = { edges.map { self.element("preview.target.\($0)").value as? String } }
        let areas = { edges.filter { self.element("preview.\($0)").exists } }

        // While the trackpad is off a click still opens the edge, with the switch that turns the trackpad on.
        XCTAssertEqual(clickable(), ["Off", "Off", "Off", "Off"])
        openInPreview("top")
        XCTAssertFalse(element("preview.settings.top").isEnabled, "this trackpad is off")
        flip("preview.settings.on")
        XCTAssertTrue(element("preview.settings.top").isEnabled)
        chooseInPreview("Zoom", for: "top")
        XCTAssertTrue(eventually { areas() == ["left", "right", "top"] }, "\(areas())")
        snapshot("preview-edge-settings")
        closeInPreview()
        chooseInPreview("Custom shortcuts", for: "bottom")
        record(in: element("preview.settings.bottom.more"))
        closeInPreview()
        chooseInPreview("Off", for: "right")
        closeInPreview()

        showEdgeSliders(of: "Built‑in trackpad")
        XCTAssertEqual(clickable(), ["Off", "Off", "Off", "Off"])
        openInPreview("left")
        flip("preview.settings.on")
        chooseInPreview("Switch tabs", for: "left")
        closeInPreview()
        chooseInPreview("Undo / redo", for: "bottom")
        closeInPreview()

        for relaunched in [false, true] {
            if relaunched { relaunch("-keepSettings") }
            expect("edgeSliders.builtIn", on: true)
            expect("edgeSliders.external", on: true)
            showEdgeSliders(of: "Magic Trackpad")
            expectEdgeSliders(["Brightness", "Off", "Zoom", "Custom shortcuts"], fine: false, haptics: true)
            XCTAssertEqual(element("edgeSliders.bottom.more").value as? String, "⇧⌘K")
            XCTAssertEqual(clickable(), ["Brightness", "Off", "Zoom", "Custom shortcuts"])
            XCTAssertTrue(eventually { areas() == ["left", "top", "bottom"] }, "\(areas())")
            snapshot("preview-edges-magic-trackpad")
            showEdgeSliders(of: "Built‑in trackpad")
            expectEdgeSliders(["Switch tabs", "Volume", "Off", "Undo / redo"], fine: false, haptics: true)
            XCTAssertEqual(clickable(), ["Switch tabs", "Volume", "Off", "Undo / redo"])
            XCTAssertTrue(eventually { areas() == ["left", "right", "bottom"] }, "\(areas())")
            snapshot("preview-edges-built-in")
        }
        openInPreview("left")
        XCTAssertEqual(element("preview.settings.left").value as? String, "Switch tabs")
    }

    func testOneClickSwitchesToAnotherEdgeOrClosesIt() {
        openSettings()
        show("Gestures")
        let left = element("preview.settings.left"), top = element("preview.settings.top"), target = element("preview.target.top")
        openInPreview("left")
        // Only a click that macOS cancelled, which leaves the left edge open, is repeated.
        attempt("click the top edge", until: { !left.exists }) { target.click() }
        XCTAssertTrue(top.waitForExistence(timeout: 2), "the same click opens the other edge")
        attempt("click the top edge again", until: { !top.exists }) { target.click() }
        pause(0.5)
        XCTAssertFalse(top.exists, "it stays closed")
    }

    /// A corner belongs to the nearest edge, a click just outside the pad counts, and the middle does nothing.
    func testPreviewEdgesDoNotCoverEachOther() {
        openSettings()
        show("Gestures")
        element("preview.target.right").hover()
        pause(0.5)
        snapshot("preview-edge-hover")
        let left = element("preview.target.left").frame, top = element("preview.target.top").frame
        let window = app.windows.firstMatch
        let clickAt = { (x: CGFloat, y: CGFloat) in
            window.coordinate(withNormalizedOffset: .zero)
                .withOffset(CGVector(dx: x - window.frame.minX, dy: y - window.frame.minY)).click()
        }
        // The targets reach a little outside the pad, and the strip inside them is 8 mm wide.
        let corner = CGPoint(x: left.minX, y: top.minY)
        for (edge, x, y) in [("left", 14, 24), ("top", 24, 14), ("left", 3, 60), ("top", 60, 3)] as [(String, CGFloat, CGFloat)] {
            let settings = element("preview.settings.\(edge)")
            attempt("click \(x), \(y) from the corner", until: { settings.exists }) { clickAt(corner.x + x, corner.y + y) }
        }
        closeInPreview()
        clickAt(top.midX, left.midY)
        pause(1)
        XCTAssertFalse(element("preview.settings.on").exists, "the middle of the pad isn't an edge")
    }

    /// Up to 1.7.0 both trackpads shared everything but their on/off switch. Launch arguments stand in for
    /// those saved settings: UserDefaults reads `-key value` as if it had been saved.
    func testUpgradeGivesBothTrackpadsTheSharedEdgeSliders() {
        let actions = #"{"left":{"action":"zoom"},"right":{"action":"undo"},"top":{"action":"custom","more":"#
            + #"{"keyCode":40,"modifiers":1048576,"label":"⌘K"}},"bottom":{"action":"off"}}"#
        let hex = actions.utf8.map { String(format: "%02x", $0) }.joined()
        relaunch("-edgeSlidersBuiltIn", "NO", "-edgeSlidersExternal", "YES", "-edgeActions", "<\(hex)>",
                 "-edgeSliderFine", "YES", "-edgeSliderHaptics", "NO")
        expect("edgeSliders.builtIn", on: false)
        expect("edgeSliders.external", on: true)
        for trackpad in ["Built‑in trackpad", "Magic Trackpad"] {
            showEdgeSliders(of: trackpad)
            expectEdgeSliders(["Zoom", "Undo / redo", "Custom shortcuts", "Off"], fine: true, haptics: false)
            XCTAssertEqual(element("edgeSliders.top.more").value as? String, "⌘K")
        }

        // The first change saves both; from then on the old settings aren't read.
        flip("edgeSliders.haptics")
        relaunch("-keepSettings")
        expect("edgeSliders.builtIn", on: false)
        expect("edgeSliders.external", on: true)
        expectEdgeSliders(["Zoom", "Undo / redo", "Custom shortcuts", "Off"], fine: true, haptics: true)
        showEdgeSliders(of: "Built‑in trackpad")
        expectEdgeSliders(["Zoom", "Undo / redo", "Custom shortcuts", "Off"], fine: true, haptics: false)
    }

    func testSpeedButtonsStepByHundredths() {
        openSettings()
        show("Orientation")
        let value = { self.element("speed.pointer.value").value as? String }
        let shown = { (v: Double) in "\(v.formatted(.number.precision(.fractionLength(0...2))))×" }
        XCTAssertEqual(value(), shown(1))
        for (button, speed) in [("increase", 1.01), ("decrease", 1), ("decrease", 0.99)] {
            let before = value()
            click(element("speed.pointer.\(button)"), until: { value() != before })
            XCTAssertEqual(value(), shown(speed))
        }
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
        let close = element("whatsNew.close")
        click(element("about.whatsNew"), until: { close.exists })
        snapshot("whats-new")
        click(close, until: { !close.exists })
    }
}
