import Foundation
import ServiceManagement

/// Set by the UI tests (`-uiTesting`): keeps them away from the user's settings and permission prompts.
let isUITesting = ProcessInfo.processInfo.arguments.contains("-uiTesting")

/// Persists settings in UserDefaults and publishes them to the engine.
@MainActor
final class SettingsRepository {
    static let shared = SettingsRepository()
    /// Snapshot read by the event tap on every event.
    nonisolated static let engine = Locked(EngineConfig())

    private let defaults: UserDefaults

    private init() {
        guard isUITesting else {
            defaults = .standard
            migrateFromOldIdentifier()
            decideTutorial()
            return
        }
        // UI tests get their own store, wiped on every launch, starting with remapping off.
        // `-firstLaunch` starts it as a new install, `-keepSettings` keeps what the last launch saved.
        let arguments = ProcessInfo.processInfo.arguments
        let suite = "com.lazycatlabs.trackpadrotator.uitests"
        defaults = UserDefaults(suiteName: suite)!
        if !arguments.contains("-keepSettings") { defaults.removePersistentDomain(forName: suite) }
        if arguments.contains("-firstLaunch") { decideTutorial() }
        defaults.set(false, forKey: "enabled")
        decideTutorial()
    }

    // MARK: Tutorial

    /// True from a new install's first launch until the tutorial is finished or closed.
    var needsTutorial: Bool { !defaults.bool(forKey: "tutorialSeen") }

    func markTutorialSeen() { defaults.set(true, forKey: "tutorialSeen") }

    /// Decided once, before anything else is saved: people upgrading from a version without the tutorial don't get it.
    private func decideTutorial() {
        guard defaults.object(forKey: "tutorialSeen") == nil else { return }
        let hasSettings = ["enabled", "launchAtLoginDefaultApplied"].contains { defaults.object(forKey: $0) != nil }
        // Earlier versions saved nothing outside /Applications until a setting changed, but a granted permission
        // still shows the app was used. UI tests skip this: it depends on the Mac they run on.
        let permissions = PermissionsRepository.shared
        let hasPermission = !isUITesting && (permissions.accessibilityGranted || permissions.inputMonitoringGranted)
        defaults.set(hasSettings || hasPermission, forKey: "tutorialSeen")
    }

    // MARK: Settings

    /// Copies settings saved under an earlier bundle identifier, once, so upgrading keeps them.
    /// Privacy grants (Accessibility, Input Monitoring) belong to the old identifier and can't be carried over.
    private func migrateFromOldIdentifier() {
        guard defaults.object(forKey: "enabled") == nil,
              let old = ["lazycatlabs.trackpadrotator", "local.trackpadrotator"]
                  .lazy.compactMap({ self.defaults.persistentDomain(forName: $0) }).first else { return }
        // Not copied: the login item belongs to the old identifier, so the new one registers its own.
        for (key, value) in old where key != "launchAtLoginDefaultApplied" {
            defaults.set(value, forKey: key)
        }
    }

    func load() -> EngineConfig {
        var c = EngineConfig()
        let d = defaults
        if d.object(forKey: "enabled") != nil { c.enabled = d.bool(forKey: "enabled") }
        c.transform.rotation = Rotation(rawValue: d.integer(forKey: "rotation")) ?? .none
        c.transform.swapXY = d.bool(forKey: "swapXY")
        c.transform.invertX = d.bool(forKey: "invertX")
        c.transform.invertY = d.bool(forKey: "invertY")
        if d.object(forKey: "applyToPointer") != nil { c.applyToPointer = d.bool(forKey: "applyToPointer") }
        if d.object(forKey: "applyToScroll") != nil { c.applyToScroll = d.bool(forKey: "applyToScroll") }
        if d.object(forKey: "swipeNavigation") != nil { c.swipeNavigation = d.bool(forKey: "swipeNavigation") }
        if d.object(forKey: "notificationCenterSwipe") != nil {
            c.notificationCenterSwipe = d.bool(forKey: "notificationCenterSwipe")
        }
        if d.object(forKey: "dockSwipes") != nil { c.dockSwipes = d.bool(forKey: "dockSwipes") }
        c.builtInEdgeSliders = loadEdgeSliders("builtInEdgeSliders", oldSwitch: "edgeSlidersBuiltIn")
        c.externalEdgeSliders = loadEdgeSliders("externalEdgeSliders", oldSwitch: "edgeSlidersExternal")
        c.builtInCorners = loadCorners("builtInCorners")
        c.externalCorners = loadCorners("externalCorners")
        c.edgeSlidersOnly = d.bool(forKey: "edgeSlidersOnly")
        c.target = DeviceTarget(rawValue: d.integer(forKey: "target")) ?? .externalTrackpads
        if d.object(forKey: "pointerSpeed") != nil { c.pointerSpeed = d.double(forKey: "pointerSpeed") }
        if d.object(forKey: "scrollSpeed") != nil { c.scrollSpeed = d.double(forKey: "scrollSpeed") }
        Self.engine.set(c)
        return c
    }

    /// Up to 1.7.0 both trackpads shared everything but their on/off switch. Those keys are only read
    /// until the first save, so upgrading gives each trackpad a copy of what was shared.
    private func loadEdgeSliders(_ key: String, oldSwitch: String) -> EdgeSliderSettings {
        if let data = defaults.data(forKey: key),
           let saved = try? JSONDecoder().decode(EdgeSliderSettings.self, from: data) { return saved }
        var old = EdgeSliderSettings(on: defaults.bool(forKey: oldSwitch), fine: defaults.bool(forKey: "edgeSliderFine"))
        if let data = defaults.data(forKey: "edgeActions"),
           let actions = try? JSONDecoder().decode(EdgeActions.self, from: data) { old.actions = actions }
        if defaults.object(forKey: "edgeSliderHaptics") != nil { old.haptics = defaults.bool(forKey: "edgeSliderHaptics") }
        return old
    }

    private func loadCorners(_ key: String) -> CornerActions {
        defaults.data(forKey: key).flatMap { try? JSONDecoder().decode(CornerActions.self, from: $0) } ?? CornerActions()
    }

    func save(_ config: EngineConfig) {
        defaults.set(config.enabled, forKey: "enabled")
        defaults.set(config.transform.rotation.rawValue, forKey: "rotation")
        defaults.set(config.transform.swapXY, forKey: "swapXY")
        defaults.set(config.transform.invertX, forKey: "invertX")
        defaults.set(config.transform.invertY, forKey: "invertY")
        defaults.set(config.applyToPointer, forKey: "applyToPointer")
        defaults.set(config.applyToScroll, forKey: "applyToScroll")
        defaults.set(config.swipeNavigation, forKey: "swipeNavigation")
        defaults.set(config.notificationCenterSwipe, forKey: "notificationCenterSwipe")
        defaults.set(config.dockSwipes, forKey: "dockSwipes")
        if let data = try? JSONEncoder().encode(config.builtInEdgeSliders) { defaults.set(data, forKey: "builtInEdgeSliders") }
        if let data = try? JSONEncoder().encode(config.externalEdgeSliders) { defaults.set(data, forKey: "externalEdgeSliders") }
        if let data = try? JSONEncoder().encode(config.builtInCorners) { defaults.set(data, forKey: "builtInCorners") }
        if let data = try? JSONEncoder().encode(config.externalCorners) { defaults.set(data, forKey: "externalCorners") }
        defaults.set(config.edgeSlidersOnly, forKey: "edgeSlidersOnly")
        defaults.set(config.target.rawValue, forKey: "target")
        defaults.set(config.pointerSpeed, forKey: "pointerSpeed")
        defaults.set(config.scrollSpeed, forKey: "scrollSpeed")
        Self.engine.set(config)
    }

    // MARK: Launch at login

    var launchAtLogin: Bool { SMAppService.mainApp.status == .enabled }

    func setLaunchAtLogin(_ on: Bool) {
        do {
            if on {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
        } catch {
            NSLog("TrackpadRotator: launch at login change failed: \(error)")
        }
    }

    /// Turn on launch at login once, the first time the installed copy runs.
    /// Dev builds elsewhere are skipped so they don't register a temporary path.
    func applyLaunchAtLoginDefault() {
        guard !defaults.bool(forKey: "launchAtLoginDefaultApplied"),
              Bundle.main.bundlePath.hasPrefix("/Applications/") else { return }
        defaults.set(true, forKey: "launchAtLoginDefaultApplied")
        try? SMAppService.mainApp.register()
    }
}
