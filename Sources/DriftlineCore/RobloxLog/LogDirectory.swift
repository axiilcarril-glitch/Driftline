import Foundation

public enum LogDirectory {
    public static var defaultURL: URL {
        FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Logs/Roblox", isDirectory: true)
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
