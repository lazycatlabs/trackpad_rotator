import AppKit
import Carbon.HIToolbox
import os

private let log = Logger(subsystem: "com.lazycatlabs.trackpadrotator", category: "corner")

/// Presses the key for each step of an edge slider or for a corner's double tap, as the keyboard would. The microphone's level has no
/// key and is set directly.
@MainActor
enum EdgeKeys {
    // NX_KEYTYPE_* from IOKit's ev_keymap.h.
    private static let soundUp = 0, soundDown = 1, brightnessUp = 2, brightnessDown = 3
    private static let mute = 7, play = 16
    private static let next = 17, previous = 18, illuminationUp = 21, illuminationDown = 22

    /// Ticks wait for the trackpad here, not on the main thread, which has to keep the pointer moving.
    private nonisolated static let ticks = DispatchQueue(label: "com.lazycatlabs.trackpadrotator.ticks", qos: .userInteractive)
    /// Microphone levels are set here for the same reason, one step after the other.
    private static let levels = DispatchQueue(label: "com.lazycatlabs.trackpadrotator.levels", qos: .userInteractive)

    /// ⌘ is down for the app switcher, from a slide's first step until `letGoOfCommand`.
    private static var holdsCommand = false
    /// A slide is switching apps now. After one ends, ⌘ can stay down for a while (see `letGoOfCommand`).
    private static var isSwitchingApps = false

    static func perform(_ event: EdgeSlideEvent) {
        switch event {
        case let .step(setting, steps, sliders, device):
            perform(setting, steps: steps, fine: sliders.fine, haptic: sliders.haptics ? (device, sliders.hapticStrength) : nil)
        case .endSwitchingApps:
            isSwitchingApps = false
            letGoOfCommand()
        }
    }

    /// `haptic` is the `deviceID` of the trackpad to tick on each step and how hard, or nil for no ticks.
    static func perform(_ setting: EdgeSetting, steps: Int, fine: Bool, haptic: (device: UInt64, strength: HapticStrength)?) {
        let more = steps > 0
        for _ in 0..<abs(steps) {
            switch setting.action {
            case .off: return
            case .volume: pressMedia(more ? soundUp : soundDown, fine: fine)
            case .brightness: pressMedia(more ? brightnessUp : brightnessDown, fine: fine)
            case .keyboardBrightness: pressMedia(more ? illuminationUp : illuminationDown, fine: fine)
            case .microphone:
                levels.async { if MicrophoneLevel.step(up: more, fine: fine) { tick(haptic) } }
                continue
            case .tracks: pressMedia(more ? next : previous, fine: false)
            case .seek: // the arrow keys, with the flags a keyboard sends for them
                press(more ? kVK_RightArrow : kVK_LeftArrow, [.maskSecondaryFn, .maskNumericPad])
            case .zoom:
                // "+" has its own key on some layouts; on the others ⌘= is what zooms in.
                press(more ? keyCode(for: "+") ?? keyCode(for: "=") ?? kVK_ANSI_Equal
                           : keyCode(for: "-") ?? kVK_ANSI_Minus, .maskCommand)
            case .tabs: press(kVK_Tab, more ? .maskControl : [.maskControl, .maskShift])
            case .apps: stepThroughApps(more)
            case .undo: press(keyCode(for: "z") ?? kVK_ANSI_Z, more ? [.maskCommand, .maskShift] : .maskCommand)
            case .custom:
                guard let key = more ? setting.more : setting.less else { return }
                press(Int(key.keyCode), CGEventFlags(rawValue: key.modifiers))
            }
            tick(haptic)
        }
    }

    /// Runs the action of a corner that was double tapped. `haptic` is as above.
    static func perform(_ setting: CornerSetting, haptic: (device: UInt64, strength: HapticStrength)?) {
        switch setting.action {
        case .off: return
        case .mute: pressMedia(mute, fine: false)
        case .playPause: pressMedia(play, fine: false)
        case .shortcut:
            guard let key = setting.shortcut else { return }
            press(Int(key.keyCode), CGEventFlags(rawValue: key.modifiers))
        case .openApp:
            guard let app = setting.app else { return }
            guard (try? app.checkResourceIsReachable()) == true else { // moved or deleted: no tick either
                log.error("no app at \(app.path, privacy: .private)")
                return
            }
            NSWorkspace.shared.openApplication(at: app, configuration: .init()) { _, error in
                if let error { log.error("couldn't open \(app.path, privacy: .private): \(error.localizedDescription, privacy: .private)") }
            }
        }
        tick(haptic)
    }

    /// A tick on Force Touch trackpads, so each step can be felt. It goes straight to the trackpad: macOS
    /// drops most ticks sent through NSHapticFeedbackManager in quick succession.
    private nonisolated static func tick(_ haptic: (device: UInt64, strength: HapticStrength)?) {
        guard let haptic else { return }
        ticks.async {
            if MTBTick(haptic.device, haptic.strength.pattern) { return }
            // macOS picks the trackpad for this one: not another one when the slide's own has gone.
            guard TouchMonitor.shared.snapshot().contains(where: { $0.info.deviceID == haptic.device }) else { return }
            DispatchQueue.main.async {
                NSHapticFeedbackManager.defaultPerformer.perform(.levelChange, performanceTime: .now)
            }
        }
    }

    /// Opens macOS's app switcher, or moves through it: it stays open for as long as ⌘ is down.
    /// These keys skip the HID level, so that its state still tells whether someone is really holding ⌘.
    private static func stepThroughApps(_ forward: Bool) {
        if !holdsCommand { post(kVK_Command, down: true, .maskCommand, at: .cgSessionEventTap) }
        holdsCommand = true
        isSwitchingApps = true
        for down in [true, false] {
            post(kVK_Tab, down: down, forward ? .maskCommand : [.maskCommand, .maskShift], at: .cgSessionEventTap)
        }
    }

    /// Opens the app picked in the switcher. Does nothing unless a slide is holding ⌘.
    static func letGoOfCommand() {
        guard holdsCommand else { return }
        // Someone is holding ⌘ too, and the switcher closes when they let go. Look again until then: a ⌘ shortcut
        // from another slide can look like a held ⌘ until the next real event.
        if CGEventSource.flagsState(.hidSystemState).contains(.maskCommand) {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
                MainActor.assumeIsolated { if !isSwitchingApps { letGoOfCommand() } } // a new slide lets go itself
            }
            return
        }
        holdsCommand = false
        post(kVK_Command, down: false, [], at: .cgSessionEventTap)
    }

    private static func post(_ key: Int, down: Bool, _ flags: CGEventFlags, at tap: CGEventTapLocation = .cghidEventTap) {
        let event = CGEvent(keyboardEventSource: nil, virtualKey: CGKeyCode(key), keyDown: down)
        event?.flags = flags
        event?.post(tap: tap)
    }

    private static func press(_ key: Int, _ flags: CGEventFlags) {
        // Tab switchers wait for Control to be let go, so press and release it for real.
        let control = flags.contains(.maskControl)
        if control { post(kVK_Control, down: true, .maskControl) }
        post(key, down: true, flags)
        post(key, down: false, flags)
        if control { post(kVK_Control, down: false, []) }
    }

    /// `fine` holds Shift+Option, which macOS takes as a smaller step (half of one on macOS 27).
    private static func pressMedia(_ key: Int, fine: Bool) {
        for state in [0xA, 0xB] { // down, up
            var flags = NSEvent.ModifierFlags(rawValue: UInt(state << 8))
            if fine { flags.formUnion([.shift, .option]) }
            let event = NSEvent.otherEvent(with: .systemDefined, location: .zero, modifierFlags: flags,
                                           timestamp: 0, windowNumber: 0, context: nil,
                                           subtype: 8, data1: (key << 16) | (state << 8), data2: -1)
            event?.cgEvent?.post(tap: .cghidEventTap)
        }
    }

    /// The key that types `character` on the current layout without modifiers: Z isn't where US
    /// keyboards have it on a German one. Nil when no key does, e.g. on a Cyrillic layout, where
    /// macOS matches ⌘ shortcuts by the US position.
    static func keyCode(for character: Character) -> Int? {
        guard let source = TISCopyCurrentKeyboardLayoutInputSource()?.takeRetainedValue(),
              let property = TISGetInputSourceProperty(source, kTISPropertyUnicodeKeyLayoutData) else { return nil }
        let data = Unmanaged<CFData>.fromOpaque(property).takeUnretainedValue() as Data
        return data.withUnsafeBytes { bytes in
            guard let layout = bytes.bindMemory(to: UCKeyboardLayout.self).baseAddress else { return nil }
            return (0..<kVK_ANSI_KeypadDecimal).first { code in // stops short of the keypad
                var dead: UInt32 = 0, length = 0
                var chars = [UniChar](repeating: 0, count: 4)
                let status = UCKeyTranslate(layout, UInt16(code), UInt16(kUCKeyActionDown), 0, UInt32(LMGetKbdType()),
                                            OptionBits(kUCKeyTranslateNoDeadKeysMask), &dead, chars.count, &length, &chars)
                return status == noErr && String(utf16CodeUnits: chars, count: length) == String(character)
            }
        }
    }
}

extension KeyShortcut {
    /// The key press in `event`, labelled the way menus show it.
    @MainActor init(_ event: NSEvent) {
        // Fn and keypad stay in: macOS's own arrow and F-key shortcuts need them.
        let flags = event.modifierFlags.intersection([.control, .option, .shift, .command, .function, .numericPad])
        let symbols: [(NSEvent.ModifierFlags, String)] = [(.control, "⌃"), (.option, "⌥"), (.shift, "⇧"), (.command, "⌘")]
        let names: [Int: String] = [
            kVK_LeftArrow: "←", kVK_RightArrow: "→", kVK_UpArrow: "↑", kVK_DownArrow: "↓",
            kVK_Return: "↩", kVK_ANSI_KeypadEnter: "⌤", kVK_Tab: "⇥", kVK_Space: "Space", kVK_Delete: "⌫", kVK_ForwardDelete: "⌦",
            kVK_Home: "↖", kVK_End: "↘", kVK_PageUp: "⇞", kVK_PageDown: "⇟",
        ]
        let typed = event.characters(byApplyingModifiers: []) ?? ""
        var name = names[Int(event.keyCode)] ?? typed.uppercased()
        if let c = typed.utf16.first, (NSF1FunctionKey...NSF35FunctionKey).contains(Int(c)) {
            name = "F\(Int(c) - NSF1FunctionKey + 1)"
        }
        self.init(keyCode: event.keyCode, modifiers: UInt64(flags.rawValue),
                  label: symbols.filter { flags.contains($0.0) }.map(\.1).joined() + name)
    }
}
