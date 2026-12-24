// Installs a real GitHub release over a throwaway app. Run with Scripts/check-update.sh.

import Foundation

@main
enum UpdateCheck {
    static let id = "com.lazycatlabs.trackpadrotator"

    /// Passes only for `expected`, so a failed download can't pose as a rejection.
    static func fails(_ label: String, with expected: UpdateInstaller.Failure, _ body: @Sendable () async throws -> Void) async {
        do { try await body() } catch {
            guard error as? UpdateInstaller.Failure == expected else { fatalError("\(label): expected \(expected), got \(error)") }
            return print("ok: \(label) (\(error))")
        }
        fatalError("should have failed: \(label)")
    }

    static func main() async throws {
        let files = FileManager.default
        let app = URL(filePath: CommandLine.arguments[1]).appending(path: "Trackpad Rotator.app")
        let old = app.appending(path: "old.txt")
        try files.createDirectory(at: app, withIntermediateDirectories: true)
        try Data().write(to: old)

        let api = URL(string: "https://api.github.com/repos/lazycatlabs/trackpad_rotator/releases/latest")!
        let latest = try JSONDecoder().decode(Release.self, from: try await URLSession.shared.data(from: api).0)

        await fails("another bundle identifier, as in Debug builds", with: .untrusted) {
            try await UpdateInstaller.install(latest, replacing: app, identifier: id + ".debug")
        }
        await fails("an older build under a newer tag", with: .wrongVersion) {
            let zip = Release.Asset(name: "TrackpadRotator-99.0.0.zip", browser_download_url: latest.zip!.browser_download_url)
            let fake = Release(tag_name: "v99.0.0", body: nil, html_url: latest.html_url, assets: [zip])
            try await UpdateInstaller.install(fake, replacing: app, identifier: id)
        }
        precondition(files.fileExists(atPath: old.path), "a rejected update must leave the app alone")

        try await UpdateInstaller.install(latest, replacing: app, identifier: id)
        precondition(!files.fileExists(atPath: old.path), "the old app is gone")
        try UpdateInstaller.verify(app, identifier: id)
        print("ok: installed \(latest.version)")

        try Data("x".utf8).write(to: app.appending(path: "Contents/Resources/extra"))
        await fails("a tampered app", with: .untrusted) { try UpdateInstaller.verify(app, identifier: id) }
    }
}
