import SwiftUI

/// What double tapping each corner does on the trackpad picked.
struct CornerTapSection: View {
    @Environment(SettingsViewModel.self) private var settings

    var body: some View {
        @Bindable var settings = settings
        let shown = $settings.shownCorners
        VStack(alignment: .leading, spacing: Spacing.sm) {
            Picker("Settings for", selection: $settings.showsBuiltInEdgeSliders) {
                Text("Built‑in trackpad").tag(true)
                Text("Magic Trackpad").tag(false)
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .accessibilityIdentifier("cornerTaps.device")
            CornerRow(title: "Top left", identifier: "cornerTaps.topLeft", setting: shown.topLeft)
            CornerRow(title: "Top right", identifier: "cornerTaps.topRight", setting: shown.topRight)
            CornerRow(title: "Bottom left", identifier: "cornerTaps.bottomLeft", setting: shown.bottomLeft)
            CornerRow(title: "Bottom right", identifier: "cornerTaps.bottomRight", setting: shown.bottomRight)
            Text("Tap twice quickly with one finger, within \(CornerTapTracker.size.formatted()) mm of the corner. Corners are as you see them, after the orientation you picked. If Tap to click is on in System Settings, macOS may also click where the pointer is.")
                .font(.caption2)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// One corner and the action it runs, with a second row for the shortcut or app.
private struct CornerRow: View {
    var title: LocalizedStringKey
    var identifier: String
    @Binding var setting: CornerSetting

    var body: some View {
        HStack(spacing: Spacing.md) {
            Text(title)
                .frame(width: Metrics.CornerTap.titleWidth, alignment: .leading)
                .accessibilityHidden(true) // the picker carries the same label
            Picker(title, selection: $setting.action) {
                ForEach(CornerAction.allCases) { Text($0.title).tag($0) }
            }
            .labelsHidden()
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityIdentifier(identifier)
        }
        Group {
            switch setting.action {
            case .shortcut:
                ShortcutRecorder(title: "Shortcut", systemImage: "keyboard",
                                 identifier: "\(identifier).shortcut", shortcut: $setting.shortcut)
            case .openApp:
                AppPicker(identifier: "\(identifier).app", app: $setting.app)
            case .off, .mute, .playPause:
                EmptyView()
            }
        }
        .padding(.leading, Metrics.CornerTap.titleWidth + Spacing.md)
    }
}

/// A button that shows an app and, once clicked, asks for another one.
private struct AppPicker: View {
    @Environment(SettingsViewModel.self) private var settings
    var identifier: String
    @Binding var app: URL?

    private static weak var openPanel: NSOpenPanel?

    private var name: String? { app?.deletingPathExtension().lastPathComponent }

    var body: some View {
        Button(action: choose) {
            Label {
                if let name { Text(verbatim: name) } else { Text("Choose…") }
            } icon: {
                Image(systemName: "app")
            }
            .lineLimit(1)
            .frame(maxWidth: .infinity)
        }
        .help("Click to choose the app")
        .accessibilityLabel("App to open")
        .accessibilityValue(name.map { Text(verbatim: $0) } ?? Text("Not set"))
        .accessibilityIdentifier(identifier)
    }

    /// An `NSOpenPanel` rather than `.fileImporter`, which would go away with the menu bar panel when that closes.
    private func choose() {
        Self.openPanel?.cancel(nil) // or a second click would stack another one on top
        let panel = NSOpenPanel()
        Self.openPanel = panel
        panel.allowedContentTypes = [.application]
        panel.directoryURL = app?.deletingLastPathComponent() ?? URL(filePath: "/Applications")
        NSApp.activate(ignoringOtherApps: true)
        let builtIn = settings.showsBuiltInEdgeSliders
        panel.begin {
            guard $0 == .OK, let url = panel.url else { return }
            settings.showsBuiltInEdgeSliders = builtIn // `app` is the shown trackpad's, which may be the other one by now
            app = url
        }
    }
}

private extension CornerAction {
    var title: LocalizedStringKey {
        switch self {
        case .off: "Off"
        case .mute: "Mute"
        case .playPause: "Play / pause"
        case .shortcut: "Press a shortcut"
        case .openApp: "Open an app"
        }
    }
}
