import AppKit
import DriftlineCore

/// Finds, verifies and installs updates from this app's own GitHub releases.
/// Nothing installs without the user clicking Update, and never with an admin password.
@MainActor
@Observable
final class Updater {
    enum State: Equatable { case idle, available(ReleaseInfo), working(String), failed(String) }
    private(set) var state = State.idle

    var configured: Bool { AppInfo.githubOwner != "OWNER" }

    func check() async {
        guard configured, let url = URL(string: AppInfo.latestReleaseAPI) else { return }
        guard let (data, resp) = try? await URLSession.shared.data(from: url),
              (resp as? HTTPURLResponse)?.statusCode == 200,
              let release = ReleaseInfo.parse(data, owner: AppInfo.githubOwner, repo: AppInfo.githubRepo),
              Version.isNewer(release.version, than: DriftlineCore.version) else { return }
        state = .available(release)
    }

    func install(_ release: ReleaseInfo) async {
        do {
            guard let requirement = SignatureCheck.ownRequirement() else {
                throw UpdateError("This copy of Driftline isn't signed, so it can't check updates. Download the new version from GitHub instead.")
            }
            let current = Bundle.main.bundleURL
            let parent = current.deletingLastPathComponent()
            guard FileManager.default.isWritableFile(atPath: parent.path) else {
                throw UpdateError("Driftline can't replace itself in \(parent.path). Download the new version from GitHub instead.")
            }

            state = .working("Downloading \(release.version)…")
            let (tmpZip, resp) = try await URLSession.shared.download(from: release.zipURL)
            guard (resp as? HTTPURLResponse)?.statusCode == 200 else { throw UpdateError("Download failed.") }

            state = .working("Checking the signature…")
            let newApp = try await Task.detached { () throws -> URL in
                let work = FileManager.default.temporaryDirectory.appendingPathComponent("driftline-update-\(UUID().uuidString)")
                try FileManager.default.createDirectory(at: work, withIntermediateDirectories: true)
                let p = Process()
                p.executableURL = URL(fileURLWithPath: "/usr/bin/ditto")
                p.arguments = ["-x", "-k", "--norsrc", "--noextattr", tmpZip.path, work.path]
                try p.run(); p.waitUntilExit()
                guard p.terminationStatus == 0 else { throw UpdateError("The download couldn't be unpacked.") }
                let apps = (try FileManager.default.contentsOfDirectory(at: work, includingPropertiesForKeys: nil)).filter { $0.pathExtension == "app" }
                guard apps.count == 1, let app = apps.first else { throw UpdateError("The download doesn't contain exactly one app.") }
                guard SignatureCheck.isRealBundle(app, within: work) else { throw UpdateError("Update refused: the app in the download isn't a real app folder.") }
                // Stray Finder metadata would fail the strict check even on a genuine update.
                let x = Process(); x.executableURL = URL(fileURLWithPath: "/usr/bin/xattr"); x.arguments = ["-cr", app.path]
                try x.run(); x.waitUntilExit()
                guard SignatureCheck.satisfies(appAt: app, requirement: requirement) else {
                    throw UpdateError("Update refused: it isn't signed by the Driftline certificate.")
                }
                return app
            }.value

            state = .working("Installing…")
            var trashed: NSURL?
            try FileManager.default.trashItem(at: current, resultingItemURL: &trashed)
            do {
                try FileManager.default.moveItem(at: newApp, to: current)
            } catch {
                if let t = trashed as URL? { try? FileManager.default.moveItem(at: t, to: current) }   // put the old one back
                throw error
            }

            state = .working("Restarting…")
            let relaunch = Process()
            relaunch.executableURL = URL(fileURLWithPath: "/bin/sh")
            relaunch.arguments = ["-c", "sleep 1; /usr/bin/open \"$0\"", current.path]
            try relaunch.run()
            NSApp.terminate(nil)
        } catch {
            state = .failed((error as? UpdateError)?.message ?? error.localizedDescription)
        }
    }
}

struct UpdateError: Error { let message: String; init(_ m: String) { message = m } }
