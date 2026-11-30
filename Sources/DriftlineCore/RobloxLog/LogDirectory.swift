import Foundation

public enum LogDirectory {
    public static var defaultURL: URL {
        FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Logs/Roblox", isDirectory: true)
    }

    /// All game-client logs (`*_Player_*_last.log`), excluding crash-handler logs.
    public static func playerLogs(in dir: URL) -> [URL] {
        let names = (try? FileManager.default.contentsOfDirectory(atPath: dir.path)) ?? []
        return names.filter { $0.contains("_Player_") && $0.hasSuffix("_last.log") && !$0.contains("CrashHandler") }
            .map { dir.appendingPathComponent($0) }
    }

    /// Newest game-client log (`*_Player_*_last.log`), excluding crash-handler logs.
    public static func newestPlayerLog(in dir: URL) -> URL? {
        let fm = FileManager.default
        guard let names = try? fm.contentsOfDirectory(atPath: dir.path) else { return nil }
        var best: (URL, Date)?
        for name in names where name.contains("_Player_") && name.hasSuffix("_last.log") && !name.contains("CrashHandler") {
            let url = dir.appendingPathComponent(name)
            guard let mtime = (try? fm.attributesOfItem(atPath: url.path))?[.modificationDate] as? Date else { continue }
            if best == nil || mtime > best!.1 { best = (url, mtime) }
        }
        return best?.0
    }
}
