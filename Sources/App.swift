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
                    if isUITesting {
                        // They open on the screen in use, and XCTest can fail to take screenshots on any but the main one.
                        try? await Task.sleep(for: .milliseconds(100)) // until the window is there
                        let screen = NSScreen.screens[0].visibleFrame
                        let top = NSPoint(x: screen.minX, y: screen.maxY) // room for the menus below
                        for window in NSApp.windows where window.canBecomeMain { window.setFrameTopLeftPoint(top) }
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
