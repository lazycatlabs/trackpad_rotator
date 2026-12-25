import SwiftUI

/// The step-by-step tutorial: opens by itself on a new install, and from the About tab any time after.
struct TutorialPage: View {
    @Environment(SettingsViewModel.self) private var settings
    @Environment(\.dismiss) private var dismiss
    @State private var step: Step = .welcome

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.xl) {
            Text(step.title)
                .font(.title2.bold())
                .accessibilityIdentifier("tutorial.title")
            VStack(alignment: .leading, spacing: Spacing.xxl) { content }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            Divider()
            footer
        }
        .padding(Spacing.page)
        .frame(width: Metrics.Tutorial.size.width, height: Metrics.Tutorial.size.height)
        // Closing the window counts as seen too. The window keeps its state, so start over next time.
        .onDisappear {
            step = .welcome
            // Quitting calls this too, but the app exits before the next main loop turn, so the tutorial comes back.
            DispatchQueue.main.async { settings.markTutorialSeen() }
        }
    }

    @ViewBuilder private var content: some View {
        switch step {
        case .welcome: WelcomeSection()
        case .permissions:
            Text("macOS asks you to allow two things. Click Request for each one, then turn on Trackpad Rotator in System Settings. If macOS wants to quit and reopen the app, let it: the tutorial comes back.")
                .fixedSize(horizontal: false, vertical: true)
            GroupBox { PermissionsSection().padding(Spacing.sm) }
        case .orientation:
            Text("Pick how your trackpad is turned, then move a finger away from you. When the dot on the right moves up, it's set.")
                .fixedSize(horizontal: false, vertical: true)
            TouchPreviewSection(transform: settings.config.transform, target: settings.config.target)
                .frame(maxWidth: .infinity)
            GroupBox { OrientationSection().padding(Spacing.sm) }
        case .done: DoneSection()
        }
    }

    private var footer: some View {
        HStack {
            if step != .done {
                Button("Skip") { dismiss() }
                    .accessibilityIdentifier("tutorial.skip")
            }
            Spacer()
            Text("Step \(step.rawValue + 1) of \(Step.allCases.count)")
                .font(.caption)
                .foregroundStyle(.secondary)
            Spacer()
            if step != .welcome {
                Button("Back") { move(by: -1) }
                    .accessibilityIdentifier("tutorial.back")
            }
            if step != .done {
                Button("Next") { move(by: 1) }
                    .keyboardShortcut(.defaultAction)
                    .accessibilityIdentifier("tutorial.next")
            } else {
                Button("Done") { dismiss() }
                    .keyboardShortcut(.defaultAction)
                    .accessibilityIdentifier("tutorial.done")
            }
        }
    }

    /// Reads `step` when pressed: the Return shortcut keeps its first closure, so a captured next step goes stale.
    private func move(by offset: Int) {
        step = Step(rawValue: step.rawValue + offset) ?? step
    }
}

extension TutorialPage {
    enum Step: Int, CaseIterable {
        case welcome, permissions, orientation, done

        var title: LocalizedStringKey {
            switch self {
            case .welcome: "Welcome to Trackpad Rotator"
            case .permissions: "Allow access"
            case .orientation: "Match your trackpad"
            case .done: "You're all set"
            }
        }
    }
}

private struct WelcomeSection: View {
    var body: some View {
        Image(nsImage: NSApp.applicationIconImage)
            .resizable()
            .frame(width: Metrics.Tutorial.appIcon, height: Metrics.Tutorial.appIcon)
            .frame(maxWidth: .infinity)
            .accessibilityHidden(true)
        Text("Turn your Magic Trackpad 90°, 180° or 270°, and the pointer, scrolling and swipes still follow your fingers.")
            .fixedSize(horizontal: false, vertical: true)
        Tip(icon: "lock.shield", title: "Allow access", detail: "Two macOS permissions let the app read the trackpad and move the pointer.")
        Tip(icon: "rotate.right", title: "Match your trackpad", detail: "Tell the app which way it's turned and check it with a live preview.")
    }
}

private struct DoneSection: View {
    var body: some View {
        Tip(icon: "menubar.rectangle", title: "Find it in the menu bar",
            detail: "Click the rotate icon at the top of your screen to turn remapping on or off, change the orientation or set the speed.")
        Tip(icon: "slider.horizontal.below.rectangle", title: "Try the edge sliders",
            detail: "Slide one finger along an edge to change the volume, brightness and more. Turn them on under Gestures in Touch Preview & Settings.")
        Tip(icon: "laptopcomputer", title: "Using the built-in trackpad?",
            detail: "Only external trackpads are remapped at first. Choose all trackpads under Gestures, in Apply to.")
        Tip(icon: "graduationcap", title: "See this again",
            detail: "Open Touch Preview & Settings from the menu bar, then About, then Tutorial.")
    }
}

private struct Tip: View {
    var icon: String
    var title: LocalizedStringKey
    var detail: LocalizedStringKey

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: Spacing.lg) {
            Image(systemName: icon)
                .foregroundStyle(Color.accentColor)
                .frame(width: Metrics.Main.rowIconWidth)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: Spacing.xxs) {
                Text(title).font(.headline)
                Text(detail)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .accessibilityElement(children: .combine)
    }
}
