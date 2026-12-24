import AppKit

/// Presses the key for each step of an edge slider, as the keyboard would.
@MainActor
enum EdgeKeys {
    // NX_KEYTYPE_* from IOKit's ev_keymap.h.
    private static let soundUp = 0, soundDown = 1, brightnessUp = 2, brightnessDown = 3

    static func perform(_ setting: EdgeSetting, steps: Int, haptic: Bool) {
        let more = steps > 0
        for _ in 0..<abs(steps) {
            switch setting.action {
            case .off: return
            case .volume: pressMedia(more ? soundUp : soundDown)
            case .brightness: pressMedia(more ? brightnessUp : brightnessDown)
            }
            // A tick on Force Touch trackpads, so each step can be felt.
            if haptic { NSHapticFeedbackManager.defaultPerformer.perform(.levelChange, performanceTime: .now) }
        }
    }

    private static func pressMedia(_ key: Int) {
        for state in [0xA, 0xB] { // down, up
            let flags = NSEvent.ModifierFlags(rawValue: UInt(state << 8))
            let event = NSEvent.otherEvent(with: .systemDefined, location: .zero, modifierFlags: flags,
                                           timestamp: 0, windowNumber: 0, context: nil,
                                           subtype: 8, data1: (key << 16) | (state << 8), data2: -1)
            event?.cgEvent?.post(tap: .cghidEventTap)
        }
    }
}
