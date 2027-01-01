// Checks the edge slider's logic without a trackpad. Run with Scripts/check-edge-sliders.sh.

import AppKit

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

        // An app with a profile gets its own edges; any other app, or none, the normal ones. Each can be changed alone.
        let finder = "com.apple.finder"
        var apps = mine
        apps.profiles = [.init(id: finder, name: "Finder", actions: all), .init(id: "other", name: "Other")]
        precondition(apps[app: finder] == all && apps[app: "other"] == EdgeActions())
        precondition(apps[app: "unknown"] == saved && apps[app: nil] == saved && mine[app: finder] == saved)
        precondition(decode(try! JSONEncoder().encode(apps)) == apps)
        apps[app: finder].bottom.action = .zoom
        apps[app: "unknown"].top.action = .tabs
        precondition(apps[app: finder].bottom.action == .zoom && apps[app: finder].top == all.top)
        precondition(apps.actions.top.action == .tabs && apps.actions.bottom == saved.bottom && apps[app: "other"] == EdgeActions())
        // Settings saved before there were profiles keep everything else.
        let withoutProfiles = try! JSONSerialization.data(withJSONObject: fields.filter { $0.key != "profiles" })
        precondition(decode(withoutProfiles) == mine && mine.profiles.isEmpty)

        // A slide keeps the edges it started with when another app comes to the front halfway.
        var tracker = EdgeSliderTracker(), halfway = Set<EdgeAction>()
        for i in 0...50 {
            let touch = TouchPoint(id: 1, state: 4, x: 0.01, y: 0.1 + Float(i) / 50 * 0.8, size: 1)
            if let (setting, _) = tracker.update(touching: [touch], widthMM: width, heightMM: height, transform: AxisTransform(),
                                                 actions: i < 25 ? all : saved, fine: false) { halfway.insert(setting.action) }
        }
        precondition(halfway == [.brightness], "\(halfway)")

        // The engine follows the app in front. An app without a bundle id, like this one, gets the normal edges.
        let monitor = TouchMonitor.shared
        monitor.followFrontApp()
        for app in NSRunningApplication.runningApplications(withBundleIdentifier: finder) + [NSRunningApplication.current] {
            NSWorkspace.shared.notificationCenter.post(name: NSWorkspace.didActivateApplicationNotification, object: nil,
                                                       userInfo: [NSWorkspace.applicationUserInfoKey: app])
            precondition(monitor.frontApp.get() == app.bundleIdentifier)
        }
        precondition(monitor.frontApp.get() == nil)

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
