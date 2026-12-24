import AppKit

/// Presses the key for each step of an edge slider, as the keyboard would.
@MainActor
enum EdgeKeys {
    // NX_KEYTYPE_* from IOKit's ev_keymap.h.
    private static let soundUp = 0, soundDown = 1, brightnessUp = 2, brightnessDown = 3
    private static let next = 17, previous = 18, illuminationUp = 21, illuminationDown = 22

    static func perform(_ setting: EdgeSetting, steps: Int, fine: Bool, haptic: Bool) {
        let more = steps > 0
        for _ in 0..<abs(steps) {
            switch setting.action {
            case .off: return
            case .volume: pressMedia(more ? soundUp : soundDown, fine: fine)
            case .brightness: pressMedia(more ? brightnessUp : brightnessDown, fine: fine)
            case .keyboardBrightness: pressMedia(more ? illuminationUp : illuminationDown, fine: fine)
            case .tracks: pressMedia(more ? next : previous, fine: false)
            }
            // A tick on Force Touch trackpads, so each step can be felt.
            if haptic { NSHapticFeedbackManager.defaultPerformer.perform(.levelChange, performanceTime: .now) }
        }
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
}
