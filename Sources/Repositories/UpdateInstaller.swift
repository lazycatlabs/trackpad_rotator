import AppKit
import Security

/// Downloads a release's zip, checks it's really ours, and swaps it in for the running app.
enum UpdateInstaller {
    enum Failure: Error { case noZip, download, unzip, untrusted, wrongVersion }

    /// Replaces the app at `appURL` with `release`. Nothing is touched until the download has passed every check.
    /// Debug builds have their own bundle identifier, so for them this always throws `untrusted`.
    static func install(_ release: Release, replacing appURL: URL, identifier: String) async throws {
        guard let zip = release.zip else { throw Failure.noZip }
        let (download, response) = try await URLSession.shared.download(from: zip.browser_download_url)
        defer { try? FileManager.default.removeItem(at: download) }
        guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw Failure.download }

        // On the app's own volume, so the swap is a rename. Throws when the app runs from a read-only place
        // (a mounted DMG, or a quarantined copy macOS has translocated).
        let files = FileManager.default
        let folder = try files.url(for: .itemReplacementDirectory, in: .userDomainMask, appropriateFor: appURL, create: true)
        defer { try? files.removeItem(at: folder) }

        let ditto = try Process.run(URL(filePath: "/usr/bin/ditto"), arguments: ["-x", "-k", download.path, folder.path])
        ditto.waitUntilExit()
        guard ditto.terminationStatus == 0 else { throw Failure.unzip }

        let newApp = folder.appending(path: "Trackpad Rotator.app")
        try verify(newApp, identifier: identifier)
        // A validly signed older build under a newer tag would be a downgrade.
        let info = NSDictionary(contentsOf: newApp.appending(path: "Contents/Info.plist"))
        guard info?["CFBundleShortVersionString"] as? String == release.version else { throw Failure.wrongVersion }

        _ = try files.replaceItemAt(appURL, withItemAt: newApp, options: .usingNewMetadataOnly)
    }

    /// Passes only for an intact app with this identifier, signed with our team's Developer ID.
    static func verify(_ app: URL, identifier: String) throws {
        let rule = """
            anchor apple generic and identifier "\(identifier)" \
            and certificate leaf[field.1.2.840.113635.100.6.1.13] exists \
            and certificate leaf[subject.OU] = "53KYGKG9B9"
            """
        var code: SecStaticCode?
        var requirement: SecRequirement?
        let flags = SecCSFlags(rawValue: kSecCSCheckAllArchitectures | kSecCSCheckNestedCode | kSecCSStrictValidate)
        guard SecStaticCodeCreateWithPath(app as CFURL, [], &code) == errSecSuccess, let code,
              SecRequirementCreateWithString(rule as CFString, [], &requirement) == errSecSuccess, let requirement,
              SecStaticCodeCheckValidity(code, flags, requirement) == errSecSuccess
        else { throw Failure.untrusted }
    }

    /// Quits, and opens the app again once this process is gone, so two copies never remap at once.
    @MainActor static func relaunch() throws {
        let script = #"while kill -0 "$0" 2>/dev/null; do sleep 0.1; done; open "$1""#
        try Process.run(URL(filePath: "/bin/sh"),
                        arguments: ["-c", script, "\(ProcessInfo.processInfo.processIdentifier)", Bundle.main.bundlePath])
        // An open sheet (What's New) would otherwise block quitting.
        for window in NSApp.windows { window.preventsApplicationTerminationWhenModal = false }
        NSApp.terminate(nil)
    }
}
