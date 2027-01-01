import Foundation

/// How the trackpad is physically turned relative to you.
enum Rotation: Int, CaseIterable, Identifiable {
    case none = 0
    case cw90 = 90
    case r180 = 180
    case ccw90 = 270

    var id: Int { rawValue }

    var label: String {
        switch self {
        case .none: "0°"
        case .cw90: "90° ↻"
        case .r180: "180°"
        case .ccw90: "90° ↺"
        }
    }

    var longLabel: String {
        switch self {
        case .none: "Normal (not rotated)"
        case .cw90: "Rotated 90° clockwise"
        case .r180: "Upside down (180°)"
        case .ccw90: "Rotated 90° counter‑clockwise"
        }
    }
}

enum DeviceTarget: Int, CaseIterable, Identifiable {
    case externalTrackpads = 0
    case allTrackpads = 1

    var id: Int { rawValue }

    var label: String {
        switch self {
        case .externalTrackpads: "External trackpads only (Magic Trackpad)"
        case .allTrackpads: "All trackpads (incl. built‑in)"
        }
    }
}

/// Maps a vector in the trackpad's own frame to a vector in your frame.
/// Coordinates are screen-style: +x right, +y down.
struct AxisTransform: Equatable {
    var rotation: Rotation = .none
    var swapXY = false
    var invertX = false
    var invertY = false

    func apply(_ x: Double, _ y: Double) -> (x: Double, y: Double) {
        var a = x, b = y
        switch rotation {
        case .none: break
        // Pad turned clockwise: its +x points down at you, its +y points left.
        case .cw90: (a, b) = (-y, x)
        case .r180: (a, b) = (-x, -y)
        case .ccw90: (a, b) = (y, -x)
        }
        if swapXY { swap(&a, &b) }
        if invertX { a = -a }
        if invertY { b = -b }
        return (a, b)
    }

    var isIdentity: Bool {
        let p = apply(1, 2)
        return p.x == 1 && p.y == 2
    }
}

/// What sliding one finger along an edge does.
enum EdgeAction: String, CaseIterable, Identifiable, Codable {
    case off, brightness, volume, keyboardBrightness, microphone, tracks, seek, zoom, tabs, apps, undo, custom

    var id: Self { self }
}

/// How fast an edge slider changes things as the finger moves.
enum EdgeSpeed: String, CaseIterable, Identifiable, Codable {
    case slow, normal, fast

    var id: Self { self }

    /// Multiplies the finger travel each step takes.
    var travel: Double {
        switch self {
        case .slow: 2
        case .normal: 1
        case .fast: 0.5
        }
    }
}

/// How hard the trackpad taps back on each step of an edge slider.
enum HapticStrength: String, CaseIterable, Identifiable, Codable {
    case light, medium, strong

    var id: Self { self }

    /// The trackpad's own number for this tick (see `MTBTick`). Undocumented.
    var pattern: Int32 {
        switch self {
        case .light: 3
        case .medium: 4
        case .strong: 6
        }
    }
}

/// A key press recorded by the user.
struct KeyShortcut: Equatable, Codable {
    var keyCode: UInt16
    /// `NSEvent.ModifierFlags`, which share their bits with `CGEventFlags`.
    var modifiers: UInt64
    /// How it's shown, e.g. "⇧⌘K", in the keyboard layout it was recorded with.
    var label: String
}

struct EdgeSetting: Equatable, Codable {
    var action = EdgeAction.off
    /// Pressed on each step up or right, and down or left, when the action is `custom`.
    var more: KeyShortcut?
    var less: KeyShortcut?
    /// How far in from this edge, in mm, a finger can land to start a slide.
    var width = 8.0
    var speed = EdgeSpeed.normal
    /// Down or left is more, instead of up or right. Read `isReversed` instead.
    var reversed = false

    /// Custom shortcuts are recorded per direction, so there's nothing to reverse.
    var isReversed: Bool { reversed && action != .custom }
}

extension EdgeSetting {
    /// A field missing from the saved value, because it was added later, gets its default. Add new fields here too.
    init(from decoder: Decoder) throws {
        let saved = try decoder.container(keyedBy: CodingKeys.self)
        action = try saved.decode(EdgeAction.self, forKey: .action)
        more = try saved.decodeIfPresent(KeyShortcut.self, forKey: .more)
        less = try saved.decodeIfPresent(KeyShortcut.self, forKey: .less)
        width = try saved.decodeIfPresent(Double.self, forKey: .width) ?? width
        speed = try saved.decodeIfPresent(EdgeSpeed.self, forKey: .speed) ?? speed
        reversed = try saved.decodeIfPresent(Bool.self, forKey: .reversed) ?? reversed
    }
}

/// What each edge of the trackpad does, as you see it after the rotation.
struct EdgeActions: Equatable, Codable {
    var left = EdgeSetting(action: .brightness)
    var right = EdgeSetting(action: .volume)
    var top = EdgeSetting()
    var bottom = EdgeSetting()

    func contains(_ action: EdgeAction) -> Bool { [left, right, top, bottom].contains { $0.action == action } }
}

/// What the edges do instead while one app is in front.
struct EdgeProfile: Equatable, Codable, Identifiable {
    /// The app's bundle id.
    var id: String
    /// Saved too, so an app that isn't installed any more still has a name.
    var name: String
    var actions = EdgeActions()
}

/// Edge sliders on one kind of trackpad: one finger along an edge runs that edge's action.
struct EdgeSliderSettings: Equatable, Codable {
    var on = false
    var actions = EdgeActions()
    /// Apps with edges of their own; every other app uses `actions`. Look them up with `self[app:]`.
    var profiles: [EdgeProfile] = []
    /// Smaller steps for volume, brightness and microphone level, like holding Shift+Option on the keyboard.
    var fine = false
    /// A haptic tick on each step, on trackpads that have Force Touch.
    var haptics = true
    var hapticStrength = HapticStrength.strong
}

extension EdgeSliderSettings {
    /// What the edges do while `app` (a bundle id) is in front: its profile's edges, or the normal ones without a profile.
    subscript(app app: String?) -> EdgeActions {
        get { profiles.first { $0.id == app }?.actions ?? actions }
        set {
            if let i = profiles.firstIndex(where: { $0.id == app }) { profiles[i].actions = newValue } else { actions = newValue }
        }
    }

    /// A field missing from the saved value, because it was added later, gets its default. Add new fields here too.
    init(from decoder: Decoder) throws {
        self.init()
        let saved = try decoder.container(keyedBy: CodingKeys.self)
        on = try saved.decodeIfPresent(Bool.self, forKey: .on) ?? on
        actions = try saved.decodeIfPresent(EdgeActions.self, forKey: .actions) ?? actions
        profiles = try saved.decodeIfPresent([EdgeProfile].self, forKey: .profiles) ?? profiles
        fine = try saved.decodeIfPresent(Bool.self, forKey: .fine) ?? fine
        haptics = try saved.decodeIfPresent(Bool.self, forKey: .haptics) ?? haptics
        hapticStrength = try saved.decodeIfPresent(HapticStrength.self, forKey: .hapticStrength) ?? hapticStrength
    }
}

/// A corner of the trackpad, as you see it after the rotation.
enum Corner: String, CaseIterable, Identifiable {
    case topLeft, topRight, bottomLeft, bottomRight

    var id: Self { self }

    init(isRight: Bool, isBottom: Bool) {
        self = isBottom ? (isRight ? .bottomRight : .bottomLeft) : (isRight ? .topRight : .topLeft)
    }
}

/// What double tapping a corner does.
enum CornerAction: String, CaseIterable, Identifiable, Codable {
    case off, mute, playPause, shortcut, openApp

    var id: Self { self }
}

struct CornerSetting: Equatable, Codable {
    var action = CornerAction.off
    /// Pressed when the action is `shortcut`.
    var shortcut: KeyShortcut?
    /// Opened when the action is `openApp`.
    var app: URL?
}

/// What double tapping each corner does on one kind of trackpad.
struct CornerActions: Equatable, Codable {
    var topLeft = CornerSetting()
    var topRight = CornerSetting()
    var bottomLeft = CornerSetting()
    var bottomRight = CornerSetting()

    subscript(corner: Corner) -> CornerSetting {
        switch corner {
        case .topLeft: topLeft
        case .topRight: topRight
        case .bottomLeft: bottomLeft
        case .bottomRight: bottomRight
        }
    }

    var areAllOff: Bool { Corner.allCases.allSatisfy { self[$0].action == .off } }
}

extension CornerActions {
    /// A corner missing from the saved value gets its default. Add new fields here too.
    init(from decoder: Decoder) throws {
        let saved = try decoder.container(keyedBy: CodingKeys.self)
        topLeft = try saved.decodeIfPresent(CornerSetting.self, forKey: .topLeft) ?? topLeft
        topRight = try saved.decodeIfPresent(CornerSetting.self, forKey: .topRight) ?? topRight
        bottomLeft = try saved.decodeIfPresent(CornerSetting.self, forKey: .bottomLeft) ?? bottomLeft
        bottomRight = try saved.decodeIfPresent(CornerSetting.self, forKey: .bottomRight) ?? bottomRight
    }
}

struct EngineConfig: Equatable {
    var enabled = true
    var transform = AxisTransform()
    var applyToPointer = true
    var applyToScroll = true
    /// Turn the gesture data swipe between pages reads, so sideways swipes go back/forward.
    var swipeNavigation = true
    /// Open Notification Center when two fingers swipe left from your right edge.
    var notificationCenterSwipe = true
    /// Turn three- and four-finger swipes; System Settings still decides what they do.
    var dockSwipes = true
    /// Each kind of trackpad has its own edge sliders.
    var builtInEdgeSliders = EdgeSliderSettings()
    var externalEdgeSliders = EdgeSliderSettings()
    /// And its own corners.
    var builtInCorners = CornerActions()
    var externalCorners = CornerActions()
    /// Leave everything but the edge sliders to macOS. Read `edgeSlidersOnlyActive` or `remaps` instead.
    var edgeSlidersOnly = false
    var target: DeviceTarget = .externalTrackpads
    /// Multipliers on top of macOS's own tracking/scroll speed.
    var pointerSpeed = 1.0
    var scrollSpeed = 1.0

    var hasEdgeSliders: Bool { builtInEdgeSliders.on || externalEdgeSliders.on }
    /// Ignored while no trackpad has edge sliders, or the app would silently do nothing.
    var edgeSlidersOnlyActive: Bool { edgeSlidersOnly && hasEdgeSliders }
    /// Whether pointer, scroll and swipes are remapped at all.
    var remaps: Bool { enabled && !edgeSlidersOnlyActive }
}
