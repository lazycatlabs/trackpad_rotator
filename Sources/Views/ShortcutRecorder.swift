import SwiftUI

/// A button that shows a shortcut and, once clicked, takes the next key press as the new one.
/// Escape cancels, Delete on its own clears. Shortcuts macOS keeps for itself never reach the app.
struct ShortcutRecorder: View {
    var title: LocalizedStringKey
    var systemImage: String
    var identifier: String
    @Binding var shortcut: KeyShortcut?
    @State private var monitor: Any?

    var body: some View {
        Button(action: record) {
            Label {
                if monitor != nil {
                    Text("Press keys…")
                } else if let shortcut {
                    Text(verbatim: shortcut.label)
                } else {
                    Text("Record")
                }
            } icon: {
                Image(systemName: systemImage)
            }
            .frame(maxWidth: .infinity)
        }
        .help("Click, then press the shortcut. Escape cancels, Delete clears.")
        .accessibilityLabel(title)
        .accessibilityValue(shortcut.map { Text(verbatim: $0.label) } ?? Text("Not set"))
        .accessibilityIdentifier(identifier)
        .onDisappear(perform: stop)
    }

    private func record() {
        stop()
        // A click anywhere ends the recording too, so only one recorder listens at a time.
        monitor = NSEvent.addLocalMonitorForEvents(matching: [.keyDown, .leftMouseDown]) { event in
            stop()
            guard event.type == .keyDown else { return event }
            let new = KeyShortcut(event)
            switch new.label {
            case "\u{1B}": break
            case "⌫": shortcut = nil
            default: shortcut = new
            }
            return nil
        }
    }

    private func stop() {
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
    }
}
