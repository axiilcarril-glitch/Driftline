import Foundation
import DriftlineCore

/// A plain-text log of each run (what Driftline saw and did), kept in
/// ~/Library/Application Support/Driftline/logs/ — the last 10 runs only. Never contains webhook URLs.
@MainActor
enum RunLog {
    static var directory: URL { ConfigStore.defaultDirectory.appendingPathComponent("logs", isDirectory: true) }
    private static var handle: FileHandle?
    private static var last = ""
    private static let time: DateFormatter = { let f = DateFormatter(); f.dateFormat = "HH:mm:ss.SSS"; return f }()

    static func begin() {
        end()
        let fm = FileManager.default
        try? fm.createDirectory(at: directory, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        let stamp = { let f = DateFormatter(); f.dateFormat = "yyyy-MM-dd_HH-mm-ss"; return f.string(from: Date()) }()
        let url = directory.appendingPathComponent("run-\(stamp).log")
        fm.createFile(atPath: url.path, contents: nil, attributes: [.posixPermissions: 0o600])
        handle = try? FileHandle(forWritingTo: url)
        let old = ((try? fm.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)) ?? [])
            .filter { $0.lastPathComponent.hasPrefix("run-") }.sorted { $0.lastPathComponent > $1.lastPathComponent }
        for f in old.dropFirst(10) { try? fm.removeItem(at: f) }
        for prefix in ["reel-trace-", "reel-unreadable-"] {
            let files = ((try? fm.contentsOfDirectory(at: directory, includingPropertiesForKeys: [.contentModificationDateKey])) ?? [])
                .filter { $0.lastPathComponent.hasPrefix(prefix) }
                .sorted { $0.lastPathComponent > $1.lastPathComponent }
            for f in files.dropFirst(20) { try? fm.removeItem(at: f) }
        }
        log("Driftline \(AppInfo.versionLabel) — run started")
    }

    /// Writes a line; identical consecutive lines are skipped to keep the file small.
    static func log(_ line: String) {
        guard let handle, line != last else { return }
        last = line
        try? handle.write(contentsOf: Data("\(time.string(from: Date()))  \(line)\n".utf8))
    }

    static func end() {
        try? handle?.close()
        handle = nil
        last = ""
    }
}
