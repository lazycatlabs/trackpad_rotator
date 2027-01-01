import Foundation

/// Recognises "one finger double taps a corner" in your frame.
///
/// A tap is short and almost still, so it can't also be a slide: an edge slider only starts
/// after `EdgeSliderTracker.decideAfter` of travel, which is already too far for a tap.
struct CornerTapTracker {
    /// The touch in progress, while it can still turn out to be a tap in a corner.
    private var touch: (finger: Int32, corner: Corner, start: (x: Double, y: Double), at: Double)?
    /// The tap before this touch, if it was in a corner.
    private var previous: (corner: Corner, at: Double)?
    private var isDown = false

    static let size = 15.0          // mm from both edges that still count as the corner
    private let longestTap = 0.3    // s a finger can stay down
    private let longestPause = 0.35 // s between lifting the finger and tapping again

    /// The corner a point is in, if any: in mm from the centre of the pad as you see it.
    static func corner(at p: (x: Double, y: Double), halfWidth: Double, halfHeight: Double) -> Corner? {
        guard abs(p.x) > halfWidth - size, abs(p.y) > halfHeight - size else { return nil }
        return Corner(isRight: p.x > 0, isBottom: p.y > 0)
    }

    /// Feed every touch frame, with the trackpad's own `time` for it in seconds. Returns the corner once
    /// per double tap, as the second tap lifts. `transform` maps pad vectors to your frame.
    mutating func update(touching: [TouchPoint], widthMM: Double, heightMM: Double,
                         transform: AxisTransform, time: Double) -> Corner? {
        guard widthMM > 0, heightMM > 0 else { return nil }
        guard let t = touching.first else { // every finger lifted: was that a tap, and the second one?
            defer { touch = nil; isDown = false }
            guard isDown else { return nil }
            guard let touch, time - touch.at <= longestTap else {
                previous = nil
                return nil
            }
            guard let previous, previous.corner == touch.corner, touch.at - previous.at <= longestPause else {
                previous = (touch.corner, time) // the first one, or the first of a new pair
                return nil
            }
            self.previous = nil // a third tap starts over
            return touch.corner
        }
        // Finger position in mm from the pad's centre, turned into your frame.
        let p = transform.apply((Double(t.x) - 0.5) * widthMM, (0.5 - Double(t.y)) * heightMM)
        if !isDown {
            isDown = true
            // Half of the pad's size as you see it: its width and height trade places on a quarter turn.
            let w = transform.apply(widthMM, 0), h = transform.apply(0, heightMM)
            let halfWidth = (abs(w.x) + abs(h.x)) / 2, halfHeight = (abs(w.y) + abs(h.y)) / 2
            if let corner = Self.corner(at: p, halfWidth: halfWidth, halfHeight: halfHeight) { touch = (t.id, corner, p, time) }
        }
        // A second finger, another finger or too much travel: not a tap, however it ends.
        if let touch, touching.count > 1 || t.id != touch.finger
            || hypot(p.x - touch.start.x, p.y - touch.start.y) >= EdgeSliderTracker.decideAfter {
            self.touch = nil
        }
        return nil
    }
}
