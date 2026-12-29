// Checks the edge slider's logic without a trackpad. Run with Scripts/check-edge-sliders.sh.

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
            // Back into the pad's frame: the transform is orthogonal, so its inverse is its transpose.
            let ex = transform.apply(1, 0), ey = transform.apply(0, 1)
            let pad = (x: want.x * ex.x + want.y * ex.y, y: want.x * ey.x + want.y * ey.y)
            let touch = TouchPoint(id: 1, state: 4, x: Float(pad.x + 0.5), y: Float(0.5 - pad.y), size: 1)
            if let (a, steps) = tracker.update(touching: [touch], widthMM: width, heightMM: height,
                                               transform: transform, actions: actions, fine: fine) {
                action = a.action
                total += steps
            }
        }
        return (action, total)
    }

    static func main() {
        let all = EdgeActions(left: .init(action: .brightness), right: .init(action: .volume),
                              top: .init(action: .volume), bottom: .init(action: .brightness))
        var transforms = Rotation.allCases.map { AxisTransform(rotation: $0) }
        transforms.append(AxisTransform(rotation: .cw90, swapXY: true, invertX: true))
        for t in transforms {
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
        }

        // The same slide takes fewer steps where each one needs more travel, and more when fine.
        func steps(_ action: EdgeAction, fine: Bool = false) -> Int {
            slide((-0.49, 0.45), (-0.49, -0.45), AxisTransform(), EdgeActions(left: .init(action: action)), fine: fine).1
        }
        precondition(steps(.volume, fine: true) > steps(.volume) && steps(.volume) > steps(.zoom)
            && steps(.zoom) > steps(.tracks) && steps(.tracks) >= 1)

        let saved = EdgeActions(top: .init(action: .custom, more: .init(keyCode: 40, modifiers: 1 << 20, label: "⌘K")))
        precondition(try! JSONDecoder().decode(EdgeActions.self, from: JSONEncoder().encode(saved)) == saved)

        // Each trackpad's settings survive saving, and a field added later doesn't reset the others.
        func decode(_ json: Data) -> EdgeSliderSettings { try! JSONDecoder().decode(EdgeSliderSettings.self, from: json) }
        let mine = EdgeSliderSettings(on: true, actions: saved, fine: true, haptics: false)
        let json = try! JSONEncoder().encode(mine)
        precondition(decode(json) == mine)
        let fields = try! JSONSerialization.jsonObject(with: json) as! [String: Any]
        for (missing, expected) in [
            ("on", EdgeSliderSettings(actions: saved, fine: true, haptics: false)),
            ("actions", EdgeSliderSettings(on: true, fine: true, haptics: false)),
            ("fine", EdgeSliderSettings(on: true, actions: saved, haptics: false)),
            ("haptics", EdgeSliderSettings(on: true, actions: saved, fine: true)),
        ] {
            let older = try! JSONSerialization.data(withJSONObject: fields.filter { $0.key != missing })
            precondition(decode(older) == expected, "without \(missing)")
        }

        var c = EngineConfig()
        c.edgeSlidersOnly = true
        precondition(c.remaps, "sliders only is ignored while no trackpad has sliders")
        c.externalEdgeSliders.on = true
        precondition(!c.remaps)
        c.externalEdgeSliders.on = false
        c.builtInEdgeSliders.on = true
        precondition(!c.remaps)
        print("Edge sliders OK")
    }
}
