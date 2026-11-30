import Foundation

/// Follows the newest Roblox log on a private queue.
/// It starts at the end of the current file (history is never parsed) and switches to a
/// newer session file from its beginning when one appears.
public final class LogTailer: @unchecked Sendable {
    private let directory: URL
    private let pollInterval: TimeInterval
    private let onLine: @Sendable (String) -> Void
    private let queue = DispatchQueue(label: "driftline.logtailer")

    // Only touched on `queue`.
    private var timer: DispatchSourceTimer?
    private var file: URL?
    private var offset: UInt64 = 0
    private var pending = Data()
    /// Files that existed at start or were already followed: never re-read from the beginning.
    private var seen: Set<String> = []

    private let lock = NSLock()
    private var _currentFile: URL?
    public var currentFile: URL? { lock.lock(); defer { lock.unlock() }; return _currentFile }

    public init(directory: URL = LogDirectory.defaultURL, pollInterval: TimeInterval = 0.5,
                onLine: @escaping @Sendable (String) -> Void) {
        self.directory = directory
        self.pollInterval = pollInterval
        self.onLine = onLine
    }

    public func start() {
        queue.sync {
            guard timer == nil else { return }
            seen = Set(LogDirectory.playerLogs(in: directory).map(\.lastPathComponent))
            if let newest = LogDirectory.newestPlayerLog(in: directory) {
                setFile(newest, offset: Self.size(of: newest))
            }
            let t = DispatchSource.makeTimerSource(queue: queue)
            t.schedule(deadline: .now() + pollInterval, repeating: pollInterval)
            t.setEventHandler { [weak self] in self?.poll() }
            timer = t
            t.resume()
        }
    }

    public func stop() {
        queue.sync {
            timer?.cancel()
            timer = nil
        }
    }

    private func setFile(_ url: URL?, offset: UInt64) {
        file = url
        self.offset = offset
        pending.removeAll()
        lock.lock(); _currentFile = url; lock.unlock()
    }

    private static func size(of url: URL) -> UInt64 {
        ((try? FileManager.default.attributesOfItem(atPath: url.path))?[.size] as? NSNumber)?.uint64Value ?? 0
    }

    private func poll() {
        // Only a file we've never seen is a new session; an old file whose mtime flips back
        // (late shutdown lines, a second client) must not be replayed.
        if let newest = LogDirectory.newestPlayerLog(in: directory), newest != file,
           !seen.contains(newest.lastPathComponent) {
            if let current = file { drain(current) }   // finish the old file's tail first
            seen.insert(newest.lastPathComponent)
            setFile(newest, offset: 0)
        }
        guard let current = file else { return }
        if Self.size(of: current) < offset { setFile(current, offset: 0) } // truncated/replaced
        drain(current)
    }

    private func drain(_ url: URL) {
        guard let h = try? FileHandle(forReadingFrom: url) else { return }
        defer { try? h.close() }
        guard (try? h.seek(toOffset: offset)) != nil,
              let chunk = try? h.readToEnd(), !chunk.isEmpty else { return }
        offset += UInt64(chunk.count)
        pending.append(chunk)
        while let nl = pending.firstIndex(of: 0x0A) {
            var lineData = pending[pending.startIndex..<nl]
            if lineData.last == 0x0D { lineData = lineData.dropLast() }
            pending.removeSubrange(pending.startIndex...nl)
            onLine(String(decoding: lineData, as: UTF8.self))
        }
    }
}
