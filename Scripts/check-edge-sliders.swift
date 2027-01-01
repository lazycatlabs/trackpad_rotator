// Checks the edge sliders' and corner taps' logic without a trackpad. Run with Scripts/check-edge-sliders.sh.

import Foundation

@main
enum EdgeSliderCheck {
    static let width = 160.0, height = 115.0 // mm, Magic Trackpad

    /// Slides one finger between two points given in *your* frame, as shares of the pad from its
    /// centre (-0.5...0.5, +y down), and returns what was adjusted and by how many steps.
    static func slide(_ from: (Double, Double), _ to: (Double, Double), _ transform: AxisTransform,
                      _ actions: EdgeActions, fine: Bool = false) -> (EdgeAction?, Int) {
        var tracker = EdgeSliderTracker()
        var total = 0, action: EdgeAction?
        for i in 0...50 {
            let k = Double(i) / 50
            let want = (x: from.0 + (to.0 - from.0) * k, y: from.1 + (to.1 - from.1) * k)
            if let (a, steps) = tracker.update(touching: [touch(at: want, transform)], widthMM: width, heightMM: height,
                                               transform: transform, actions: actions, fine: fine) {
                action = a.action
                total += steps
            }
        }
        return (action, total)
    }

    /// A finger at a point in *your* frame, as the pad reports it.
    static func touch(at p: (x: Double, y: Double), _ transform: AxisTransform, id: Int32 = 1) -> TouchPoint {
        // Back into the pad's frame: the transform is orthogonal, so its inverse is its transpose.
        let ex = transform.apply(1, 0), ey = transform.apply(0, 1)
        let pad = (x: p.x * ex.x + p.y * ex.y, y: p.x * ey.x + p.y * ey.y)
        return TouchPoint(id: id, state: 4, x: Float(pad.x + 0.5), y: Float(0.5 - pad.y), size: 1)
    }

    /// One touch: where it lands (in your frame, as shares from the centre), how long it stays, how long after
    /// the previous one lifted it lands, where it has moved to when it lifts, and whether a second finger joins.
    struct Tap {
        var at: (x: Double, y: Double)
        var lasts = 0.1, pause = 0.15
        var to: (x: Double, y: Double)?
        var secondFinger = false
    }

    /// Feeds the same touches to a corner tap and an edge slider tracker, as the app does.
    /// Returns the double tapped corners and the slider's steps.
    static func run(_ taps: [Tap], _ transform: AxisTransform, _ actions: EdgeActions) -> ([Corner], Int) {
        var corners = CornerTapTracker(), slider = EdgeSliderTracker()
        var fired: [Corner] = [], steps = 0
        var time = 1000.0
        func feed(_ touching: [TouchPoint]) {
            if let corner = corners.update(touching: touching, widthMM: width, heightMM: height,
                                           transform: transform, time: time) { fired.append(corner) }
            if let (_, n) = slider.update(touching: touching, widthMM: width, heightMM: height,
                                          transform: transform, actions: actions, fine: true) { steps += n }
        }
        for (i, tap) in taps.enumerated() {
            time += tap.pause
            let frames = Int((tap.lasts / 0.008).rounded()), to = tap.to ?? tap.at, start = time
            for f in 0...frames {
                let k = Double(f) / Double(frames)
                time = start + tap.lasts * k
                // Every touch gets a new id, like on a real pad.
                var touching = [touch(at: (tap.at.x + (to.x - tap.at.x) * k, tap.at.y + (to.y - tap.at.y) * k), transform, id: Int32(i))]
                if tap.secondFinger, f > 2, f < frames - 2 { touching.append(touch(at: (0, 0), transform, id: 99)) }
                feed(touching)
            }
            feed([])
        }
        return (fired, steps)
    }

    static func checkCornerTaps(_ t: AxisTransform, _ actions: EdgeActions) {
        // The pad's size as you see it, to turn millimetres into shares of it.
        let turned = abs(t.apply(1, 0).x) < 0.5
        let w = turned ? height : width, h = turned ? width : height
        for corner in Corner.allCases {
            let right = corner == .topRight || corner == .bottomRight ? 1.0 : -1
            let bottom = corner == .bottomLeft || corner == .bottomRight ? 1.0 : -1
            /// A point this many mm in from the corner's two edges.
            func inside(_ x: Double, _ y: Double) -> (x: Double, y: Double) { (right * (0.5 - x / w), bottom * (0.5 - y / h)) }
            func expect(_ name: String, _ taps: [Tap], _ fired: [Corner]) {
                let got = run(taps, t, actions)
                precondition(got.0 == fired, "\(name), \(corner), \(t): got \(got.0)")
                precondition(got.1 == 0, "\(name), \(corner), \(t): a tap moved the edge slider by \(got.1)")
            }
            let p = inside(5, 5), middle = (x: 0.0, y: 0.0)
            expect("double tap", [Tap(at: p), Tap(at: p)], [corner])
            expect("double tap a little apart", [Tap(at: p), Tap(at: inside(12, 9), to: inside(11, 10))], [corner])
            expect("double tap at 14 mm", [Tap(at: inside(14, 14)), Tap(at: inside(14, 14))], [corner])
            expect("16 mm from one edge", [Tap(at: inside(16, 5)), Tap(at: inside(16, 5))], [])
            expect("16 mm from the other edge", [Tap(at: inside(5, 16)), Tap(at: inside(5, 16))], [])
            expect("one tap", [Tap(at: p)], [])
            expect("triple tap", [Tap(at: p), Tap(at: p), Tap(at: p)], [corner])
            expect("two double taps", [Tap(at: p), Tap(at: p), Tap(at: p), Tap(at: p)], [corner, corner])
            for other in [inside(w - 5, 5), inside(5, h - 5), inside(w - 5, h - 5), middle] {
                expect("second tap elsewhere", [Tap(at: p), Tap(at: other)], [])
                expect("a tap elsewhere in between", [Tap(at: p), Tap(at: other, lasts: 0.05, pause: 0.05), Tap(at: p, pause: 0.05)], [])
            }
            expect("too slow", [Tap(at: p), Tap(at: p, pause: 0.4)], [])
            expect("too slow, then in time", [Tap(at: p), Tap(at: p, pause: 0.4), Tap(at: p)], [corner])
            expect("first too long", [Tap(at: p, lasts: 0.35), Tap(at: p)], [])
            expect("second too long", [Tap(at: p), Tap(at: p, lasts: 0.35)], [])
            expect("two fingers first", [Tap(at: p, secondFinger: true), Tap(at: p)], [])
            expect("two fingers second", [Tap(at: p), Tap(at: p, secondFinger: true)], [])
            // Along the diagonal, so it isn't a slide either.
            expect("moved", [Tap(at: p), Tap(at: p, to: inside(9, 9))], [])
            expect("moved first", [Tap(at: p, to: inside(9, 9)), Tap(at: p)], [])

            // A slide that starts in the corner still slides, also right after a tap, and is never a tap.
            for far in [inside(5, h / 2), inside(w / 2, 5)] {
                for taps in [[Tap(at: p, lasts: 0.25, to: far)], [Tap(at: p), Tap(at: p, lasts: 0.25, to: far)]] {
                    let (fired, steps) = run(taps, t, actions)
                    precondition(fired.isEmpty && steps != 0, "slide from \(corner), \(t): got \(fired), \(steps) steps")
                }
            }
        }
    }

    static func main() {
        let all = EdgeActions(left: .init(action: .brightness), right: .init(action: .volume),
                              top: .init(action: .volume), bottom: .init(action: .brightness))
        var transforms = Rotation.allCases.map { AxisTransform(rotation: $0) }
        transforms.append(AxisTransform(rotation: .cw90, swapXY: true, invertX: true))
        for t in transforms {
            checkCornerTaps(t, all)
            func expect(_ name: String, _ got: (EdgeAction?, Int), _ action: EdgeAction?, _ sign: Int) {
                precondition(got.0 == action && got.1.signum() == sign, "\(name), \(t): got \(got)")
            }
            expect("left up", slide((-0.49, 0.3), (-0.49, -0.3), t, all), .brightness, 1)
            expect("left down", slide((-0.49, -0.3), (-0.49, 0.3), t, all), .brightness, -1)
            expect("right up", slide((0.49, 0.3), (0.49, -0.3), t, all), .volume, 1)
            expect("top right", slide((-0.3, -0.49), (0.3, -0.49), t, all), .volume, 1)
            expect("bottom left", slide((0.3, 0.49), (-0.3, 0.49), t, all), .brightness, -1)
            // In the top left corner the direction picks the edge.
            expect("corner down", slide((-0.49, -0.49), (-0.49, 0.2), t, all), .brightness, -1)
            expect("corner right", slide((-0.49, -0.49), (0.2, -0.49), t, all), .volume, 1)
            // Ordinary moves.
            expect("away from the edge", slide((-0.49, 0), (0.3, 0), t, all), nil, 0)
            expect("middle", slide((0, 0.3), (0, -0.3), t, all), nil, 0)
            expect("top is off by default", slide((-0.3, -0.49), (0.3, -0.49), t, EdgeActions()), nil, 0)

            // Each edge's own width decides how far in a finger can land. The pad's size as you see it
            // turns the distance into a share of it.
            let turned = abs(t.apply(1, 0).x) < 0.5
            let w = turned ? height : width, h = turned ? width : height
            for (mm, edgeWidth, slides) in [(12.0, 8.0, false), (12, 15, true), (6, 8, true), (6, 4, false),
                                            (19, 20, true), (21, 20, false)] {
                let x = 0.5 - mm / w, y = 0.5 - mm / h
                for (edge, from, to) in [
                    (\EdgeActions.left, (-x, 0.2), (-x, -0.2)), (\.right, (x, 0.2), (x, -0.2)),
                    (\.top, (-0.2, -y), (0.2, -y)), (\.bottom, (-0.2, y), (0.2, y)),
                ] {
                    var own = all, others = all
                    for e in [\EdgeActions.left, \.right, \.top, \.bottom] {
                        if e == edge { own[keyPath: e].width = edgeWidth } else { others[keyPath: e].width = edgeWidth }
                    }
                    let name = "\(edge), \(mm) mm in, \(edgeWidth) mm wide"
                    expect(name, slide(from, to, t, own), slides ? all[keyPath: edge].action : nil, slides ? 1 : 0)
                    // With the width on the other edges instead, this one keeps the default 8 mm.
                    expect("others, \(name)", slide(from, to, t, others), mm < 8 ? all[keyPath: edge].action : nil, mm < 8 ? 1 : 0)
                }
            }
        }

        // The same slide takes fewer steps where each one needs more travel, and more when fine.
        func steps(_ action: EdgeAction, fine: Bool = false) -> Int {
            slide((-0.49, 0.45), (-0.49, -0.45), AxisTransform(), EdgeActions(left: .init(action: action)), fine: fine).1
        }
        precondition(steps(.volume, fine: true) > steps(.volume) && steps(.volume) > steps(.zoom)
            && steps(.zoom) > steps(.tracks) && steps(.tracks) >= 1)
        precondition(steps(.keyboardBrightness) == steps(.volume)
            && steps(.keyboardBrightness, fine: true) == steps(.volume, fine: true))

        // An edge's speed changes how many steps the same slide takes, and reversing it only their direction.
        for action in EdgeAction.allCases where action != .off {
            func steps(_ speed: EdgeSpeed, reversed: Bool = false) -> Int {
                let left = EdgeSetting(action: action, speed: speed, reversed: reversed)
                return slide((-0.49, 0.45), (-0.49, -0.45), AxisTransform(), EdgeActions(left: left)).1
            }
            precondition(steps(.fast) > steps(.normal) && steps(.normal) > steps(.slow) && steps(.slow) >= 1, "\(action)")
            // Custom shortcuts are recorded per direction, so they can't be reversed.
            precondition(steps(.normal, reversed: true) == (action == .custom ? 1 : -1) * steps(.normal), "\(action)")
        }

        let saved = EdgeActions(left: .init(action: .zoom, width: 15, speed: .fast, reversed: true),
                                top: .init(action: .custom, more: .init(keyCode: 40, modifiers: 1 << 20, label: "⌘K")))
        precondition(try! JSONDecoder().decode(EdgeActions.self, from: JSONEncoder().encode(saved)) == saved)

        // Edges saved before they had a width, speed and direction get the defaults and keep the rest.
        let older = Data(#"{"action":"custom","more":{"keyCode":40,"modifiers":1048576,"label":"⌘K"}}"#.utf8)
        precondition(try! JSONDecoder().decode(EdgeSetting.self, from: older) == saved.top && saved.top.width == 8)

        // Each trackpad's settings survive saving, and a field added later doesn't reset the others.
        func decode(_ json: Data) -> EdgeSliderSettings { try! JSONDecoder().decode(EdgeSliderSettings.self, from: json) }
        let mine = EdgeSliderSettings(on: true, actions: saved, fine: true, haptics: false, hapticStrength: .light)
        let json = try! JSONEncoder().encode(mine)
        precondition(decode(json) == mine)
        let fields = try! JSONSerialization.jsonObject(with: json) as! [String: Any]
        for (missing, expected) in [
            ("on", EdgeSliderSettings(actions: saved, fine: true, haptics: false, hapticStrength: .light)),
            ("actions", EdgeSliderSettings(on: true, fine: true, haptics: false, hapticStrength: .light)),
            ("fine", EdgeSliderSettings(on: true, actions: saved, haptics: false, hapticStrength: .light)),
            ("haptics", EdgeSliderSettings(on: true, actions: saved, fine: true, hapticStrength: .light)),
            ("hapticStrength", EdgeSliderSettings(on: true, actions: saved, fine: true, haptics: false)),
        ] {
            let older = try! JSONSerialization.data(withJSONObject: fields.filter { $0.key != missing })
            precondition(decode(older) == expected, "without \(missing)")
        }

        // Corners are off until set, survive saving, and one that's missing doesn't reset the others.
        func decodeCorners(_ json: Data) -> CornerActions { try! JSONDecoder().decode(CornerActions.self, from: json) }
        precondition(EngineConfig().builtInCorners == CornerActions() && EngineConfig().externalCorners == CornerActions()
            && Corner.allCases.allSatisfy { CornerActions()[$0].action == .off })
        let corners = CornerActions(topLeft: .init(action: .mute), topRight: .init(action: .shortcut, shortcut: saved.top.more),
                                    bottomRight: .init(action: .openApp, app: URL(filePath: "/System/Applications/Calculator.app")))
        precondition(Corner.allCases.map { corners[$0].action } == [.mute, .shortcut, .off, .openApp])
        let cornersJSON = try! JSONEncoder().encode(corners)
        precondition(decodeCorners(cornersJSON) == corners)
        var withoutTopLeft = try! JSONSerialization.jsonObject(with: cornersJSON) as! [String: Any]
        withoutTopLeft["topLeft"] = nil
        precondition(decodeCorners(try! JSONSerialization.data(withJSONObject: withoutTopLeft))
            == CornerActions(topRight: corners.topRight, bottomRight: corners.bottomRight))

        var c = EngineConfig()
        c.edgeSlidersOnly = true
        precondition(c.remaps, "sliders only is ignored while no trackpad has sliders")
        c.externalEdgeSliders.on = true
        precondition(!c.remaps)
        c.externalEdgeSliders.on = false
        c.builtInEdgeSliders.on = true
        precondition(!c.remaps)
        print("Edge sliders and corner taps OK")
    }
}
