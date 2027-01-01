import AppKit
import UniformTypeIdentifiers

/// The apps that can get edges of their own. Each comes as a profile with the default edges.
@MainActor
enum AppsRepository {
    /// Apps with a Dock icon that are running now, by name.
    static func running() -> [EdgeProfile] {
        var seen = Set<String>() // an app can be open more than once
        return NSWorkspace.shared.runningApplications
            .filter { $0.activationPolicy == .regular && !$0.isTerminated }
            .compactMap { app in
                guard let id = app.bundleIdentifier, let name = app.localizedName, seen.insert(id).inserted else { return nil }
                return EdgeProfile(id: id, name: name)
            }
            .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }

    /// Runs `action` whenever an app with a Dock icon is opened or quit.
    static func onChange(_ action: @escaping @MainActor () -> Void) {
        for name in [NSWorkspace.didLaunchApplicationNotification, NSWorkspace.didTerminateApplicationNotification] {
            NSWorkspace.shared.notificationCenter.addObserver(forName: name, object: nil, queue: .main) { _ in
                MainActor.assumeIsolated { action() }
            }
        }
    }

    /// Asks for an app file. Nil when cancelled, or when the app has no bundle id to recognise it by.
    /// Not modal: that would pause the event tap's timer, which hands the pointer back to a mouse.
    static func choose() async -> EdgeProfile? {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.application]
        panel.directoryURL = URL(filePath: "/Applications")
        panel.message = String(localized: "Choose an app to give its own edges")
        panel.prompt = String(localized: "Choose")
        NSApp.activate(ignoringOtherApps: true) // from the menu bar panel, another app is in front
        guard await panel.begin() == .OK, let url = panel.url, let id = Bundle(url: url)?.bundleIdentifier else { return nil }
        return EdgeProfile(id: id, name: url.deletingPathExtension().lastPathComponent)
    }
}
