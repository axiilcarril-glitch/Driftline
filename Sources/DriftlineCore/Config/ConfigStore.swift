import Foundation

public struct ConfigStore: Sendable {
    public let directory: URL
    public var fileURL: URL { directory.appendingPathComponent("config.json") }

    public init(directory: URL) { self.directory = directory }

    public static var defaultDirectory: URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Driftline", isDirectory: true)
    }

    /// Never throws: a missing file gives defaults; an unreadable one is moved aside and reported.
    public func load() -> (config: AppConfig, warning: String?) {
        let fm = FileManager.default
        guard fm.fileExists(atPath: fileURL.path) else { return (AppConfig(), nil) }
        do {
            let data = try Data(contentsOf: fileURL)
            return (try JSONDecoder().decode(AppConfig.self, from: data), nil)
        } catch {
            let stamp = ISO8601DateFormatter().string(from: Date()).replacingOccurrences(of: ":", with: "-")
            let aside = directory.appendingPathComponent("config.broken-\(stamp).json")
            try? fm.moveItem(at: fileURL, to: aside)
            return (AppConfig(), "Settings file was unreadable and was moved to \(aside.lastPathComponent). Using defaults.")
        }
    }

    public func save(_ config: AppConfig) throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true,
                                                attributes: [.posixPermissions: 0o700])
        let enc = JSONEncoder()
        enc.outputFormatting = [.prettyPrinted, .sortedKeys]
        try enc.encode(config).write(to: fileURL, options: .atomic)
        // Webhook URLs are secrets: keep the file private to this user.
        try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: fileURL.path)
    }
}
