import SwiftUI

@main
struct TrackpadRotatorApp: App {
    @State private var status = StatusViewModel()
    @State private var settings = SettingsViewModel()
    @State private var updates = UpdateChecker()
    @Environment(\.openWindow) private var openWindow

    var body: some Scene {
        MenuBarExtra {
            MenuBarPage()
                .environment(status)
                .environment(settings)
        } label: {
            Image(systemName: settings.config.enabled ? "rotate.right.fill" : "rotate.right")
                .task {
                    if settings.needsTutorial {
                        NSApp.activate(ignoringOtherApps: true)
                        openWindow(id: "tutorial")
                    } else if isUITesting {
                        // UI tests can't click the menu bar icon, so the window opens at launch for them.
                        openWindow(id: "main")
                    }
                }
        }
        .menuBarExtraStyle(.window)

        Window("Trackpad Rotator", id: "main") {
            MainPage()
                .environment(status)
                .environment(settings)
                .environment(updates)
        }
        .windowResizability(.contentSize)

        // A window, not a sheet: a sheet would block "Quit & Reopen" when Input Monitoring is granted.
        Window("Tutorial", id: "tutorial") {
            TutorialPage()
                .environment(status)
                .environment(settings)
        }
        .windowResizability(.contentSize)
        .defaultPosition(.center)
    }
}
