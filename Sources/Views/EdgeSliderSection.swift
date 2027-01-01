import SwiftUI

/// Sliders on the trackpad's edges: on which trackpads, and what each edge does on the one picked.
struct EdgeSliderSection: View {
    @Environment(SettingsViewModel.self) private var settings
    @Environment(StatusViewModel.self) private var status

    var body: some View {
        @Bindable var settings = settings
        let shown = $settings.shownEdgeSliders
        let edges = shown[app: settings.shownEdgeApp]
        let setsMicrophone = edges.wrappedValue.contains(.microphone)
        VStack(alignment: .leading, spacing: Spacing.sm) {
            HStack(spacing: Spacing.xxl) {
                Toggle("Built‑in trackpad", isOn: $settings.config.builtInEdgeSliders.on)
                    .accessibilityIdentifier("edgeSliders.builtIn")
                Toggle("Magic Trackpad", isOn: $settings.config.externalEdgeSliders.on)
                    .accessibilityIdentifier("edgeSliders.external")
            }
            .toggleStyle(.checkbox)
            Picker("Settings for", selection: $settings.showsBuiltInEdgeSliders) {
                Text("Built‑in trackpad").tag(true)
                Text("Magic Trackpad").tag(false)
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .accessibilityIdentifier("edgeSliders.device")
            Group {
                VStack(alignment: .leading, spacing: Spacing.sm) {
                    EdgeAppRow()
                    EdgeRow(title: "Left", identifier: "edgeSliders.left", setting: edges.left)
                    EdgeRow(title: "Right", identifier: "edgeSliders.right", setting: edges.right)
                    EdgeRow(title: "Top", identifier: "edgeSliders.top", sideways: true, setting: edges.top)
                    EdgeRow(title: "Bottom", identifier: "edgeSliders.bottom", sideways: true, setting: edges.bottom)
                    if setsMicrophone, !status.microphoneIsAdjustable {
                        Text("The microphone in use has no level control, so Microphone level does nothing.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                            .accessibilityIdentifier("edgeSliders.noMicrophoneLevel")
                    }
                }
                HStack(spacing: Spacing.md) {
                    Toggle("Haptic feedback on each step", isOn: shown.haptics)
                        .toggleStyle(.checkbox)
                        .accessibilityIdentifier("edgeSliders.haptics")
                    Picker("Haptic strength", selection: shown.hapticStrength) {
                        ForEach(HapticStrength.allCases) { Text($0.title).tag($0) }
                    }
                    .labelsHidden()
                    .fixedSize()
                    .disabled(!shown.wrappedValue.haptics)
                    .help("How strong the haptic feedback is")
                    .accessibilityIdentifier("edgeSliders.hapticStrength")
                }
                Toggle("Fine steps for volume, brightness and mic", isOn: shown.fine)
                    .toggleStyle(.checkbox)
                    .accessibilityIdentifier("edgeSliders.fine")
            }
            .disabled(!shown.wrappedValue.on)
            Divider()
            Toggle("Only use the edge sliders (no remapping)", isOn: $settings.config.edgeSlidersOnly)
                .toggleStyle(.checkbox)
                .disabled(!settings.config.hasEdgeSliders)
                .accessibilityIdentifier("edgeSliders.only")
            Text("Slide one finger along an edge: up or right for more, next or redo; down or left for the opposite. The width next to each edge is how far in your finger can land; the touch preview shows it to scale. The button after it sets the edge's speed and direction. Add an app to give it edges of its own while it's in front; haptic feedback and fine steps stay the same in every app. Edges are as you see them, after the orientation you picked.")
                .font(.caption2)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .task(id: setsMicrophone) { if setsMicrophone { await status.watchMicrophone() } }
    }
}

/// Whose edges the rows below show: every app's, or those of one app while it's in front.
private struct EdgeAppRow: View {
    @Environment(SettingsViewModel.self) private var settings

    var body: some View {
        @Bindable var settings = settings
        HStack(spacing: Spacing.md) {
            Text("App")
                .frame(width: Metrics.EdgeWidth.titleWidth, alignment: .leading)
                .accessibilityHidden(true) // the picker carries the same label
            Picker("App", selection: $settings.shownEdgeApp) {
                Text("All apps").tag(String?.none)
                ForEach(settings.shownEdgeSliders.profiles) { Text($0.name).tag(String?.some($0.id)) }
            }
            .labelsHidden()
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityIdentifier("edgeSliders.app")
            Menu {
                ForEach(settings.appsToAdd) { app in
                    Button(app.name) { settings.addEdgeProfile(app) }
                }
                Divider()
                Button("Choose an app…") { Task { await settings.chooseEdgeProfileApp() } }
            } label: {
                Label("Add an app", systemImage: "plus").labelStyle(.iconOnly)
            }
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
            .fixedSize()
            .help("Give an app its own edges")
            .accessibilityIdentifier("edgeSliders.app.add")
            Button("Remove this app", systemImage: "minus") { settings.removeShownEdgeProfile() }
                .labelStyle(.iconOnly)
                .buttonStyle(.borderless)
                .disabled(settings.shownEdgeApp == nil)
                .help("Remove this app's own edges")
                .accessibilityIdentifier("edgeSliders.app.remove")
        }
    }
}

/// One edge and the action it runs, with a second row for the keys of a custom one.
/// The touch preview shows it too, when you click an edge there.
struct EdgeRow: View {
    var title: LocalizedStringKey
    var identifier: String
    /// Slides on this edge go left and right rather than up and down.
    var sideways = false
    @Binding var setting: EdgeSetting

    var body: some View {
        HStack(spacing: Spacing.md) {
            Text(title)
                .frame(width: Metrics.EdgeWidth.titleWidth, alignment: .leading)
                .accessibilityHidden(true) // the picker carries the same label
            Picker(title, selection: $setting.action) {
                ForEach(EdgeAction.allCases) { Text($0.title).tag($0) }
            }
            .labelsHidden()
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityIdentifier(identifier)
            Stepper(value: $setting.width, in: Metrics.EdgeWidth.range, step: Metrics.EdgeWidth.step) {
                Text("\(setting.width.formatted()) mm")
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
                    .fixedSize()
                    .frame(minWidth: Metrics.EdgeWidth.valueWidth, alignment: .trailing)
                    .accessibilityIdentifier("\(identifier).width.value")
            }
            .disabled(setting.action == .off)
            .help("How far in from this edge your finger can land")
            .accessibilityIdentifier("\(identifier).width")
            EdgeOptionsMenu(title: title, identifier: "\(identifier).options", setting: $setting)
                .disabled(setting.action == .off)
        }
        if setting.action == .custom {
            HStack(spacing: Spacing.md) {
                ShortcutRecorder(title: sideways ? "Left" : "Down", systemImage: sideways ? "arrow.left" : "arrow.down",
                                 identifier: "\(identifier).less", shortcut: $setting.less)
                ShortcutRecorder(title: sideways ? "Right" : "Up", systemImage: sideways ? "arrow.right" : "arrow.up",
                                 identifier: "\(identifier).more", shortcut: $setting.more)
            }
            .padding(.leading, Metrics.EdgeWidth.titleWidth + Spacing.md)
        }
    }
}

/// An edge's speed and direction, in a menu so the row stays one line.
private struct EdgeOptionsMenu: View {
    var title: LocalizedStringKey
    var identifier: String
    @Binding var setting: EdgeSetting

    var body: some View {
        Menu {
            Picker("Speed", selection: $setting.speed) {
                ForEach(EdgeSpeed.allCases) { Text($0.title).tag($0) }
            }
            .pickerStyle(.inline)
            .accessibilityIdentifier("\(identifier).speed")
            if setting.action != .custom {
                Toggle("Reverse direction", isOn: $setting.reversed)
                    .accessibilityIdentifier("\(identifier).reversed")
            }
        } label: {
            Label {
                Text("\(Text(title)) options")
            } icon: {
                Image(systemName: "ellipsis.circle")
            }
            .labelStyle(.iconOnly)
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .fixedSize()
        .help("Speed and direction")
        .accessibilityValue(setting.isReversed ? Text("\(Text(setting.speed.title)), reversed") : Text(setting.speed.title))
        .accessibilityIdentifier(identifier)
    }
}

private extension EdgeSpeed {
    var title: LocalizedStringKey {
        switch self {
        case .slow: "Slow"
        case .normal: "Normal"
        case .fast: "Fast"
        }
    }
}

private extension HapticStrength {
    var title: LocalizedStringKey {
        switch self {
        case .light: "Light"
        case .medium: "Medium"
        case .strong: "Strong"
        }
    }
}

extension EdgeAction {
    var title: LocalizedStringKey {
        switch self {
        case .off: "Off"
        case .brightness: "Brightness"
        case .volume: "Volume"
        case .keyboardBrightness: "Keyboard brightness"
        case .microphone: "Microphone level"
        case .tracks: "Previous / next track"
        case .seek: "Seek in video"
        case .zoom: "Zoom"
        case .tabs: "Switch tabs"
        case .apps: "Switch apps"
        case .undo: "Undo / redo"
        case .custom: "Custom shortcuts"
        }
    }
}
