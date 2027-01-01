import SwiftUI

/// The panel that opens from the menu bar icon.
struct MenuBarPage: View {
    @Environment(StatusViewModel.self) private var status
    @Environment(SettingsViewModel.self) private var settings
    @Environment(\.openWindow) private var openWindow
    @State private var showPermissions = false
    @State private var showCorners = false
    /// How tall the panel can be; a longer one scrolls. Until it opens somewhere, what fits every screen.
    @State private var room = NSScreen.screens.map { roomBelowMenuBar(of: $0) }.min() ?? .infinity

    var body: some View {
        AsTallAsContent(upTo: room) {
            VStack(spacing: 0) {
                ScrollView { settingsList }
                    .scrollBounceBehavior(.basedOnSize)
                buttons
            }
        }
        .frame(width: Metrics.MenuBar.width)
        // The panel becomes the key window each time it opens, on whichever screen's menu bar was clicked.
        // The first time it already is when this view appears.
        .onAppear { fit(NSApp.keyWindow) }
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.didBecomeKeyNotification)) { fit($0.object as? NSWindow) }
    }

    private func fit(_ panel: NSWindow?) {
        if let screen = panel?.screen { room = Self.roomBelowMenuBar(of: screen) }
    }

    private static func roomBelowMenuBar(of screen: NSScreen) -> CGFloat {
        screen.visibleFrame.maxY - screen.frame.minY - Spacing.md
    }

    private var settingsList: some View {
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
        }
        .padding(Metrics.MenuBar.padding)
    }

    /// Always visible, however long the settings are.
    @ViewBuilder private var buttons: some View {
        Divider().padding(.horizontal, Metrics.MenuBar.padding)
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
        .padding(Metrics.MenuBar.padding)
    }
}

/// As tall as its content, up to a limit: then a scroll view in it gets what's left. It ignores the height it's offered:
/// the menu bar panel's window first offers almost none, and a scroll view would settle for that.
private struct AsTallAsContent: Layout {
    var limit: CGFloat

    init(upTo limit: CGFloat) { self.limit = limit }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let content = subviews.first?.sizeThatFits(ProposedViewSize(width: proposal.width, height: nil)) ?? .zero
        return CGSize(width: content.width, height: min(content.height, limit))
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        subviews.first?.place(at: bounds.origin, proposal: ProposedViewSize(bounds.size))
    }
}
