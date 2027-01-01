import Foundation
import Observation

/// User-editable settings; every change is saved and handed to the engine.
@MainActor @Observable
final class SettingsViewModel {
    var config: EngineConfig {
        didSet {
            guard config != oldValue else { return }
            // Turning a trackpad's edge sliders on shows its settings.
            if config.builtInEdgeSliders.on, !oldValue.builtInEdgeSliders.on { showsBuiltInEdgeSliders = true }
            if config.externalEdgeSliders.on, !oldValue.externalEdgeSliders.on { showsBuiltInEdgeSliders = false }
            repository.save(config)
        }
    }

    /// Whose edge sliders and corners the settings show: the built-in trackpad's or the Magic Trackpad's.
    var showsBuiltInEdgeSliders: Bool
    var shownEdgeSliders: EdgeSliderSettings {
        get { showsBuiltInEdgeSliders ? config.builtInEdgeSliders : config.externalEdgeSliders }
        set {
            if showsBuiltInEdgeSliders { config.builtInEdgeSliders = newValue } else { config.externalEdgeSliders = newValue }
        }
    }

    var shownCorners: CornerActions {
        get { showsBuiltInEdgeSliders ? config.builtInCorners : config.externalCorners }
        set { if showsBuiltInEdgeSliders { config.builtInCorners = newValue } else { config.externalCorners = newValue } }
    }

    /// Whose edges the settings show: an app's (its bundle id), or nil for the ones every other app uses.
    /// Each trackpad has its own apps, so the one picked may have none on the trackpad shown.
    var shownEdgeApp: String? {
        get { shownEdgeSliders.profiles.contains { $0.id == pickedEdgeApp } ? pickedEdgeApp : nil }
        set { pickedEdgeApp = newValue }
    }
    private var pickedEdgeApp: String?

    /// Kept up to date, because SwiftUI makes a menu's items before the menu is opened.
    private var runningApps = AppsRepository.running()
    /// Running apps without edges of their own on the trackpad shown.
    var appsToAdd: [EdgeProfile] {
        runningApps.filter { app in !shownEdgeSliders.profiles.contains { $0.id == app.id } }
    }

    /// Gives an app its own edges on the trackpad shown, starting as a copy of the normal ones, and shows them.
    func addEdgeProfile(_ app: EdgeProfile) {
        if !shownEdgeSliders.profiles.contains(where: { $0.id == app.id }) {
            var profile = app
            profile.actions = shownEdgeSliders.actions
            shownEdgeSliders.profiles.append(profile)
        }
        shownEdgeApp = app.id
    }

    func chooseEdgeProfileApp() async {
        let builtIn = showsBuiltInEdgeSliders
        guard let app = await AppsRepository.choose() else { return }
        showsBuiltInEdgeSliders = builtIn // the other trackpad may be shown by now
        addEdgeProfile(app)
    }

    func removeShownEdgeProfile() {
        let app = shownEdgeApp
        shownEdgeSliders.profiles.removeAll { $0.id == app }
        shownEdgeApp = nil
    }

    var launchAtLogin: Bool {
        didSet {
            guard launchAtLogin != oldValue else { return }
            repository.setLaunchAtLogin(launchAtLogin)
        }
    }

    @ObservationIgnored private let repository: SettingsRepository

    init(repository: SettingsRepository = .shared) {
        self.repository = repository
        let config = repository.load()
        self.config = config
        showsBuiltInEdgeSliders = config.builtInEdgeSliders.on && !config.externalEdgeSliders.on
        repository.applyLaunchAtLoginDefault()
        launchAtLogin = repository.launchAtLogin
        AppsRepository.onChange { [weak self] in self?.runningApps = AppsRepository.running() }
    }

    var needsTutorial: Bool { repository.needsTutorial }
    func markTutorialSeen() { repository.markTutorialSeen() }

    func resetAxes() {
        config.transform = AxisTransform(rotation: config.transform.rotation)
    }
}
