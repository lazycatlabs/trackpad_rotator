import AppKit

/// What a slide asks for, in the order it happened.
enum EdgeSlideEvent {
    /// How many steps to move an edge's setting, with the settings and the `deviceID` of the trackpad it's on.
    case step(EdgeSetting, Int, EdgeSliderSettings, device: UInt64)
    /// The last slide that was switching apps is over, however it ended: let go of ⌘.
    case endSwitchingApps
}

/// Recognises "one finger slides along an edge", with the action chosen for each edge in your frame.
/// Up is more on the left and right edges, right is more on the top and bottom ones, unless the edge
/// is reversed. Each step is one press of the matching key (see `EdgeKeys`) and a haptic tick.
struct EdgeSliderTracker {
    /// What's being adjusted; pointer movement is held back while this is set.
    private(set) var active: EdgeSetting?
    /// This slide has stepped through the app switcher, which stays open until the slide ends.
    private(set) var isSwitchingApps = false
    /// The actions a slide could start: up/down on a side edge, sideways on the top or bottom.
    /// In a corner both are possible, and the direction of travel decides.
    private var vertical = EdgeSetting()
    private var horizontal = EdgeSetting()
    private var isVertical = false
    private var finger: Int32?
    /// What the edges did when the finger landed.
    private var landedOn: EdgeActions?
    private var start: (x: Double, y: Double)?
    private var anchor = 0.0

    static let decideAfter = 3.0 // mm of travel before it's known whether this is a slide

    /// Millimetres of travel per step: longer where one step too many is annoying.
    static func stepLength(_ action: EdgeAction, fine: Bool) -> Double {
        switch action {
        case .off, .brightness, .volume, .keyboardBrightness, .microphone: fine ? 2.5 : 5
        case .seek, .zoom, .tabs, .apps, .undo, .custom: 10
        case .tracks: 25
        }
    }

    /// Feed every touch frame. Returns the edge's setting and how many steps to move it
    /// (positive is more), or nil. `transform` maps pad vectors to your frame.
    mutating func update(touching: [TouchPoint], widthMM: Double, heightMM: Double,
                         transform: AxisTransform, actions: EdgeActions, fine: Bool) -> (EdgeSetting, Int)? {
        // One finger only; a second finger, a new finger or new settings for the edges start over.
        guard touching.count == 1, widthMM > 0, heightMM > 0,
              finger == nil || (finger == touching[0].id && landedOn == actions) else {
            self = EdgeSliderTracker()
            return nil
        }
        let t = touching[0]
        let p = transform.apply((Double(t.x) - 0.5) * widthMM, (0.5 - Double(t.y)) * heightMM)

        guard let start else {
            // Half of the pad's size as you see it: its width and height trade places on a quarter turn.
            let w = transform.apply(widthMM, 0), h = transform.apply(0, heightMM)
            let halfWidth = (abs(w.x) + abs(h.x)) / 2, halfHeight = (abs(w.y) + abs(h.y)) / 2
            finger = t.id
            landedOn = actions
            self.start = p
            if p.x < -halfWidth + actions.left.width { vertical = actions.left }
            if p.x > halfWidth - actions.right.width { vertical = actions.right }
            if p.y < -halfHeight + actions.top.width { horizontal = actions.top }
            if p.y > halfHeight - actions.bottom.width { horizontal = actions.bottom }
            return nil
        }
        guard vertical.action != .off || horizontal.action != .off else { return nil }

        guard let active else {
            let dx = p.x - start.x, dy = p.y - start.y
            guard hypot(dx, dy) >= Self.decideAfter else { return nil }
            if vertical.action != .off, abs(dy) > 2 * abs(dx) {
                self.active = vertical
                isVertical = true
                anchor = -p.y
            } else if horizontal.action != .off, abs(dx) > 2 * abs(dy) {
                self.active = horizontal
                anchor = p.x
            } else {
                vertical.action = .off // not along the edge: an ordinary pointer move
                horizontal.action = .off
            }
            return nil
        }
        // +y is down in your frame, so up is negative travel.
        let stepLength = Self.stepLength(active.action, fine: fine) * active.speed.travel
        let steps = Int(((isVertical ? -p.y : p.x) - anchor) / stepLength)
        guard steps != 0 else { return nil }
        anchor += Double(steps) * stepLength
        if active.action == .apps { isSwitchingApps = true }
        return (active, active.isReversed ? -steps : steps)
    }
}
