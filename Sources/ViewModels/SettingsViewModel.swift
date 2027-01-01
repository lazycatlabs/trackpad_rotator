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
    }

    var needsTutorial: Bool { repository.needsTutorial }
    func markTutorialSeen() { repository.markTutorialSeen() }

    func resetAxes() {
        config.transform = AxisTransform(rotation: config.transform.rotation)
    }
}
