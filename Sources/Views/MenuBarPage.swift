import SwiftUI

/// The panel that opens from the menu bar icon.
struct MenuBarPage: View {
    @Environment(StatusViewModel.self) private var status
    @Environment(SettingsViewModel.self) private var settings
    @Environment(\.openWindow) private var openWindow
    @State private var showPermissions = false
    @State private var showCorners = false

    var body: some View {
        ViewThatFits(in: .vertical) {
            panel
            ScrollView { panel }
        }
        .frame(maxHeight: roomBelowMenuBar)
    }

    /// On the smallest screen, since the panel can open on any of them. A longer panel scrolls.
    private var roomBelowMenuBar: CGFloat {
        (NSScreen.screens.map { $0.visibleFrame.maxY - $0.frame.minY }.min() ?? .infinity) - Spacing.md
    }

    private var panel: some View {
        @Bindable var settings = settings
        return VStack(alignment: .leading, spacing: Spacing.xl) {
            HStack {
                Text("Trackpad Rotator").font(.headline)
                Spacer()
                Toggle("Enabled", isOn: $settings.config.enabled)
                    .toggleStyle(.switch)
                    .labelsHidden()
                    .accessibilityIdentifier("menuBar.enabled")
            }
            StatusBanner()
            OrientationSection()
            Divider()
            ApplySection()
            SpeedSection()
            Divider()
            VStack(alignment: .leading, spacing: Spacing.sm) {
                Text("Edge sliders").font(.subheadline.weight(.semibold))
                EdgeSliderSection()
            }
            Divider()
            // Closed until asked for: with it open the panel is too long for a laptop's screen.
            DisclosureGroup("Double tap in a corner", isExpanded: $showCorners) {
                CornerTapSection().padding(.top, Spacing.sm)
            }
            .accessibilityIdentifier("menuBar.corners")
            DisclosureGroup(isExpanded: $showPermissions) {
                PermissionsSection().padding(.top, Spacing.sm)
            } label: {
                Label("Permissions", systemImage: status.allPermissionsGranted
                      ? "checkmark.shield" : "exclamationmark.shield")
            }
            Divider()
            HStack {
                Button("Touch Preview & Settings…") {
                    NSApp.activate(ignoringOtherApps: true)
                    openWindow(id: "main")
                }
                .accessibilityIdentifier("menuBar.openMain")
                Spacer()
                Button("Quit") { NSApp.terminate(nil) }
                    .accessibilityIdentifier("menuBar.quit")
            }
        }
        .padding(Metrics.MenuBar.padding)
        .frame(width: Metrics.MenuBar.width)
    }
}
