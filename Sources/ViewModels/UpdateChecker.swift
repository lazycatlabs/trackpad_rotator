import Foundation
import Observation
import os

private let log = Logger(subsystem: "com.lazycatlabs.trackpadrotator", category: "update")

let appVersion = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "?"

private let releasesAPI = "https://api.github.com/repos/lazycatlabs/trackpad_rotator/releases"

struct Release: Decodable {
    let tag_name: String
    let body: String?
    let html_url: URL
    let assets: [Asset]

    struct Asset: Decodable {
        let name: String
        let browser_download_url: URL
    }

    /// The zipped app `Scripts/release.sh` builds; the in-app update installs this one.
    var zip: Asset? { assets.first { $0.name == "TrackpadRotator-\(version).zip" } }

    var version: String { String(tag_name.dropFirst()) }
    /// Only `vX.Y.Z` tags count; `v2.0.0-beta` and the like are never offered.
    var isStable: Bool { tag_name.wholeMatch(of: /v\d+\.\d+\.\d+/) != nil }
    func isNewer(than other: String) -> Bool {
        version.compare(other, options: .numeric) == .orderedDescending
    }
}

/// Reads GitHub Releases: the latest one is the update, the one tagged with this build is "What's New".
@MainActor @Observable
final class UpdateChecker {
    enum State: Equatable { case idle, checking, upToDate, failed }

    /// `installed`: the new version is in place, but this process is still the old one.
    enum Install: Equatable { case idle, installing, installed, failed }

    private(set) var state = State.idle
    private(set) var install = Install.idle
    private(set) var latest: Release?
    private(set) var current: Release?

    var updateAvailable: Bool { latest?.isNewer(than: appVersion) ?? false }

    func check() async {
        state = .checking
        do {
            // releases/latest already skips drafts and pre-releases, so no paging is needed.
            async let latest = fetch("latest")
            async let current = fetch("tags/v\(appVersion)")
            let newest = try await latest.flatMap { $0.isStable ? $0 : nil }
            // When a release is withdrawn GitHub reports the one before it, or none. It isn't offered any more then,
            // but an update already started keeps its release, and with it the progress and retry controls.
            if install == .idle || newest?.isNewer(than: appVersion) == true { self.latest = newest }
            self.current = try await current
            state = .upToDate
        } catch {
            // Leaving About cancels its check; opening it again starts a new one, whose state this must not overwrite.
            guard !Task.isCancelled else { return }
            state = .failed
        }
    }

    /// Downloads and installs the latest release, then relaunches into it. Once installed, only relaunches.
    func installLatest() async {
        guard install != .installing, updateAvailable, let latest else { return }
        do {
            if install != .installed {
                install = .installing
                try await UpdateInstaller.install(latest, replacing: Bundle.main.bundleURL,
                                                  identifier: Bundle.main.bundleIdentifier ?? "")
                install = .installed
            }
            try UpdateInstaller.relaunch()
        } catch {
            log.error("Update to \(latest.version, privacy: .public) failed: \(error, privacy: .public)")
            if install == .installing { install = .failed }
        }
    }

    /// The release at `releases/<path>`, or nil when GitHub has none (404).
    private func fetch(_ path: String) async throws -> Release? {
        var request = URLRequest(url: URL(string: "\(releasesAPI)/\(path)")!)
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        let (data, response) = try await URLSession.shared.data(for: request)
        switch (response as? HTTPURLResponse)?.statusCode {
        case 200: return try JSONDecoder().decode(Release.self, from: data)
        case 404: return nil
        default: throw URLError(.badServerResponse)
        }
    }
}
