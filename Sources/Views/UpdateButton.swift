import SwiftUI

/// Installs the available update and reopens the app. If that fails, offers the release page instead.
struct UpdateButton: View {
    let release: Release
    /// The control's `accessibilityIdentifier`; the manual download adds `.manual`.
    let id: String
    @Environment(UpdateChecker.self) private var updates

    var body: some View {
        switch updates.install {
        case .idle:
            button("Update & Relaunch")
        case .installing:
            HStack(spacing: Spacing.sm) {
                ProgressView().controlSize(.small)
                Text("Updating…").foregroundStyle(.secondary)
            }
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("\(id).progress")
        case .installed:
            button("Relaunch to Finish")
        case .failed:
            HStack(spacing: Spacing.md) {
                Text("Update failed").foregroundStyle(.secondary)
                button("Retry")
                Link("Download", destination: release.html_url)
                    .accessibilityIdentifier("\(id).manual")
            }
            .fixedSize()
        }
    }

    private func button(_ title: LocalizedStringKey) -> some View {
        Button(title, systemImage: "arrow.down.circle") { Task { await updates.installLatest() } }
            .accessibilityIdentifier(id)
    }
}
