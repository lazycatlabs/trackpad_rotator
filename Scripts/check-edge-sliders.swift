// Checks the edge sliders' and corner taps' logic without a trackpad. Run with Scripts/check-edge-sliders.sh.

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
        precondition(steps(.microphone) == steps(.volume) && steps(.microphone, fine: true) == steps(.volume, fine: true))

        // The microphone's level: 16 steps from silent to full, or 64 fine ones, then it stays there.
        for (fine, count) in [(false, 16), (true, 64)] {
            for up in [true, false] {
                var levels: [Float] = [up ? 0 : 1]
                for i in 1...count {
                    let before = levels
                    levels = MicrophoneLevel.stepped(levels, up: up, fine: fine)
                    precondition(levels != before, "step \(i) of \(count)")
                }
                precondition(levels == [up ? 1 : 0])
                precondition(MicrophoneLevel.stepped(levels, up: up, fine: fine) == levels, "already at the end")
            }
        }
        precondition(MicrophoneLevel.stepped([0.98], up: true, fine: false) == [1], "the last step is shorter")
        precondition(MicrophoneLevel.stepped([0.01], up: false, fine: true) == [0])
        // With a level per channel, the loudest moves by the step and the balance stays.
        precondition(MicrophoneLevel.stepped([0.5, 0.25], up: true, fine: false) == [0.5625, 0.28125])
        precondition(MicrophoneLevel.stepped([0.4, 0.8], up: false, fine: true).last == 0.8 - 1 / 64)
        precondition(MicrophoneLevel.stepped([1, 0.5], up: true, fine: false) == [1, 0.5], "the loudest is at the end")
        precondition(MicrophoneLevel.stepped([0.05, 0.02], up: false, fine: false) == [0, 0])
        precondition(MicrophoneLevel.stepped([0, 0], up: true, fine: false) == [0.0625, 0.0625])
        checkMicrophones()
        precondition(steps(.apps) == steps(.tabs))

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

        // The engine follows the app in front. An app without a bundle id, like this one, gets the normal edges.
        let monitor = TouchMonitor.shared
        monitor.followFrontApp()
        for app in NSRunningApplication.runningApplications(withBundleIdentifier: finder) + [NSRunningApplication.current] {
            NSWorkspace.shared.notificationCenter.post(name: NSWorkspace.didActivateApplicationNotification, object: nil,
                                                       userInfo: [NSWorkspace.applicationUserInfoKey: app])
            precondition(monitor.frontApp.get() == app.bundleIdentifier)
        }
        precondition(monitor.frontApp.get() == nil)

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

        checkSwitchingAppsEnds()
        checkFrontAppChangesDuringASlide()
        print("Edge sliders and corner taps OK")
    }

    /// However a slide that switches apps ends, the app's own touch monitor says so exactly once, after the slide's
    /// steps: until then ⌘ is held down.
    static func checkSwitchingAppsEnds() {
        func config(_ left: EdgeSetting = .init(action: .apps)) -> EngineConfig {
            var c = EngineConfig()
            c.externalEdgeSliders = EdgeSliderSettings(on: true, actions: EdgeActions(left: left))
            return c
        }
        func pad(_ index: Int32) -> [Int32: DeviceSnapshot] {
            [index: DeviceSnapshot(info: MTBDeviceInfo(index: index, builtIn: false, familyID: 0, width: Int32(width * 100),
                                                       height: Int32(height * 100), senderID: 0, deviceID: UInt64(index) + 70))]
        }
        /// A monitor with one Magic Trackpad, and what it reported: a number of steps, or "end".
        func start(_ config: EngineConfig) -> (TouchMonitor, Locked<[String]>) {
            SettingsRepository.engine.set(config)
            let log = Locked<[String]>([])
            return (TouchMonitor(devices: pad(0)) { event in
                switch event {
                case let .step(setting, steps, _, device): log.mutate { $0.append("\(setting.action) \(steps) on \(device)") }
                case .endSwitchingApps: log.mutate { $0.append("end") }
                }
            }, log)
        }
        func finger(_ id: Int32 = 1, at mm: Double, state: Int32 = 4) -> MTBTouch {
            MTBTouch(identifier: id, state: state, x: 0.01, y: Float(0.1 + mm / height), size: 1, angle: 0)
        }
        func frame(_ monitor: TouchMonitor, _ fingers: MTBTouch..., on index: Int32 = 0) {
            monitor.handle(index: index, touches: fingers, count: Int32(fingers.count), time: 0)
        }
        /// One finger up the left edge, in mm from where it landed.
        func slide(_ monitor: TouchMonitor, _ travel: ClosedRange<Int>, on index: Int32 = 0) {
            for mm in travel { frame(monitor, finger(at: Double(mm)), on: index) }
        }
        let now = CFAbsoluteTimeGetCurrent

        let endings: [(String, (TouchMonitor) -> Void)] = [
            ("the finger lifts", { frame($0) }),
            ("the finger is lifting", { frame($0, finger(at: 36, state: 6)) }),
            ("a second finger lands", { frame($0, finger(at: 36), finger(2, at: 10)) }),
            ("another finger replaces it", { frame($0, finger(2, at: 36)) }),
            ("the frames stop", { precondition(!$0.endStalledSlides(now: now() + 2)) }),
            ("the trackpads are listed again", { $0.replaceDevices(with: pad(0)) }),
            ("the trackpad is gone", { $0.replaceDevices(with: [:]) }),
            ("the edge sliders are turned off", {
                SettingsRepository.engine.mutate { $0.externalEdgeSliders.on = false }
                slide($0, 36...36)
            }),
            ("the app is turned off", {
                SettingsRepository.engine.mutate { $0.enabled = false }
                slide($0, 36...36)
            }),
            ("the edge gets another action", {
                SettingsRepository.engine.mutate { $0.externalEdgeSliders.actions.left.action = .volume }
                slide($0, 36...36)
            }),
            ("the edge is turned off", {
                SettingsRepository.engine.mutate { $0.externalEdgeSliders.actions.left.action = .off }
                slide($0, 36...36)
            }),
        ]
        let steps = ["apps 1 on 70", "apps 1 on 70", "apps 1 on 70"] // 3 mm to know it's a slide, then one per 10 mm
        for (name, end) in endings {
            let (monitor, log) = start(config())
            slide(monitor, 0...35)
            precondition(monitor.endStalledSlides(now: now() + 0.5) && log.get() == steps, "before \(name): \(log.get())")
            end(monitor)
            precondition(log.get() == steps + ["end"], "\(name): \(log.get())")
            // Nothing that comes later ends it again.
            frame(monitor)
            precondition(!monitor.endStalledSlides(now: now() + 9))
            monitor.replaceDevices(with: pad(0))
            precondition(log.get() == steps + ["end"], "after \(name): \(log.get())")
            // The next slide has an end of its own.
            SettingsRepository.engine.set(config(.init(action: .apps, reversed: true)))
            slide(monitor, 0...15)
            frame(monitor)
            precondition(log.get() == steps + ["end", "apps -1 on 70", "end"], "next slide, \(name): \(log.get())")

            // A slide that hasn't moved to another app yet, or does something else, holds nothing to let go of.
            for (setting, mm) in [(EdgeSetting(action: .apps), 9), (EdgeSetting(action: .tabs), 35)] {
                let (monitor, log) = start(config(setting))
                slide(monitor, 0...mm)
                precondition(!monitor.endStalledSlides(now: now()))
                end(monitor)
                frame(monitor)
                precondition(!log.get().contains("end"), "\(setting.action) for \(mm) mm, \(name): \(log.get())")
            }
        }

        // With slides on two trackpads at once, ⌘ stays down until both are over, one by one or together.
        func startOnTwo() -> (TouchMonitor, Locked<[String]>) {
            let (monitor, log) = start(config())
            monitor.replaceDevices(with: pad(0).merging(pad(1)) { first, _ in first })
            slide(monitor, 0...15)
            slide(monitor, 0...15, on: 1)
            return (monitor, log)
        }
        let both = ["apps 1 on 70", "apps 1 on 71"]
        let (lifted, liftedLog) = startOnTwo()
        frame(lifted)
        precondition(liftedLog.get() == both, "one finger lifted: \(liftedLog.get())")
        frame(lifted, on: 1)
        precondition(liftedLog.get() == both + ["end"], "both lifted: \(liftedLog.get())")
        let (stalled, stalledLog) = startOnTwo()
        precondition(!stalled.endStalledSlides(now: now() + 2))
        precondition(stalledLog.get() == both + ["end"], "both stalled: \(stalledLog.get())")
    }

    /// A slide keeps the edges it started with when another app comes to the front halfway; the next one gets that app's.
    static func checkFrontAppChangesDuringASlide() {
        var c = EngineConfig()
        c.externalEdgeSliders = EdgeSliderSettings(on: true, actions: EdgeActions(left: .init(action: .apps)))
        c.externalEdgeSliders.profiles = [.init(id: "editor", name: "Editor", actions: EdgeActions(left: .init(action: .zoom)))]
        SettingsRepository.engine.set(c)
        let pad = DeviceSnapshot(info: MTBDeviceInfo(index: 0, builtIn: false, familyID: 0, width: Int32(width * 100),
                                                     height: Int32(height * 100), senderID: 0, deviceID: 70))
        let log = Locked<[String]>([])
        let monitor = TouchMonitor(devices: [0: pad]) { event in
            if case let .step(setting, steps, _, _) = event { log.mutate { $0.append("\(setting.action) \(steps)") } } else { log.mutate { $0.append("end") } }
        }
        func slide(switchingTo app: String?) {
            for mm in 0...35 {
                if mm == 18 { monitor.frontApp.set(app) }
                let finger = MTBTouch(identifier: 1, state: 4, x: 0.01, y: Float(0.1 + Double(mm) / height), size: 1, angle: 0)
                monitor.handle(index: 0, touches: [finger], count: 1, time: 0)
            }
            monitor.handle(index: 0, touches: nil, count: 0, time: 0)
        }
        slide(switchingTo: "editor")
        precondition(log.get() == ["apps 1", "apps 1", "apps 1", "end"], "\(log.get())")
        log.set([])
        slide(switchingTo: nil)
        precondition(log.get() == ["zoom 1", "zoom 1", "zoom 1"], "\(log.get())")
    }

    /// Microphones that don't just take the level they're given.
    static func checkMicrophones() {
        // One that shows each level a step late still gets every step, and a tick for each level it reaches.
        var level: [Float] = [0.5], late: [Float]?
        var ticks = (0..<3).filter { i in
            MicrophoneLevel.step(up: true, fine: false, of: [1], at: Double(i) / 10, read: { level }, write: {
                level = late ?? level
                late = $0
                return true
            })
        }
        precondition(late == [0.6875] && level == [0.625] && ticks == [1, 2], "\(late!) \(level) \(ticks)")
        // Once it has settled, a level changed elsewhere is where the next step starts.
        level = [0.25]
        _ = MicrophoneLevel.step(up: true, fine: false, of: [1], at: 9, read: { level }, write: { level = $0; return true })
        precondition(level == [0.3125])

        // One with 16 levels: four fine steps make one of them, and only the step that changes it gets a tick.
        level = [0.5]
        ticks = (0..<8).filter { i in
            MicrophoneLevel.step(up: true, fine: true, of: [2], at: Double(i), read: { level }, write: {
                level = $0.map { ($0 * 16).rounded(.down) / 16 }
                return true
            })
        }
        precondition(level == [0.625] && ticks == [3, 7], "\(level) \(ticks)")

        // One channel fails once: the next step tries again from the levels there are.
        level = [0.9375, 0.46875]
        precondition(MicrophoneLevel.step(up: true, fine: false, of: [3], at: 0, read: { level }, write: { level[1] = $0[1]; return false }))
        precondition(MicrophoneLevel.step(up: true, fine: false, of: [3], at: 0.1, read: { level }, write: { level = $0; return true }))
        precondition(level[0] == 1, "\(level)")
        // The left control goes away right after a step: the right one goes on from its own level.
        level = [0.5, 0.25]
        _ = MicrophoneLevel.step(up: true, fine: false, of: [5, 1, 2], at: 0, read: { level }, write: { level = $0; return true })
        level = [level[1]]
        _ = MicrophoneLevel.step(up: true, fine: false, of: [5, 2], at: 0.1, read: { level }, write: { level = $0; return true })
        precondition(level == [0.34375], "\(level)")
        // One that fails altogether gives no tick.
        precondition(!MicrophoneLevel.step(up: false, fine: false, of: [4], at: 0, read: { [0.5] }, write: { _ in false }))
    }
}
