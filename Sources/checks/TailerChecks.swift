import Foundation
import DriftlineCore

final class LineSink: @unchecked Sendable {
    private let lock = NSLock()
    private var _lines: [String] = []
    func add(_ l: String) { lock.lock(); _lines.append(l); lock.unlock() }
    var lines: [String] { lock.lock(); defer { lock.unlock() }; return _lines }
}

private func append(_ s: String, to url: URL) throws {
    let h = try FileHandle(forWritingTo: url)
    try h.seekToEnd()
    try h.write(contentsOf: Data(s.utf8))
    try h.close()
}

private func waitUntil(_ timeout: TimeInterval = 2, _ cond: () -> Bool) -> Bool {
    let end = Date().addingTimeInterval(timeout)
    while Date() < end { if cond() { return true }; Thread.sleep(forTimeInterval: 0.02) }
    return cond()
}

@MainActor
func tailerChecks(_ t: CheckRunner) {
    t.run("tailer") {
        let dir = tempDir()
        let a = dir.appendingPathComponent("0.748_20261130T010000Z_Player_aaaa_last.log")
        var big = ""
        big.reserveCapacity(100_000 * 40)
        for i in 0..<100_000 { big += "history line \(i) [BloxstrapRPC] {}\n" }
        try Data(big.utf8).write(to: a)

        let sink = LineSink()
        let tailer = LogTailer(directory: dir, pollInterval: 0.05) { sink.add($0) }
        let t0 = Date()
        tailer.start()
        let startTime = Date().timeIntervalSince(t0)
        Thread.sleep(forTimeInterval: 0.3)
        t.check("ignores history and starts fast", sink.lines.isEmpty && startTime < 0.5, "lines=\(sink.lines.count) start=\(startTime)")

        try append("one\ntwo\n", to: a)
        t.check("emits appended lines", waitUntil { sink.lines == ["one", "two"] }, "\(sink.lines)")

        try append("thr", to: a)
        Thread.sleep(forTimeInterval: 0.2)
        let before = sink.lines.count
        try append("ee\n", to: a)
        t.check("partial line held until newline",
                before == 2 && waitUntil { sink.lines == ["one", "two", "three"] }, "\(sink.lines)")

        let crash = dir.appendingPathComponent("0.748_20261130T020000Z_Player_cccc_CrashHandler_last.log")
        try Data("crash\n".utf8).write(to: crash)
        Thread.sleep(forTimeInterval: 0.2)
        t.check("ignores CrashHandler logs", tailer.currentFile?.lastPathComponent == a.lastPathComponent && !sink.lines.contains("crash"))

        let b = dir.appendingPathComponent("0.748_20261130T030000Z_Player_bbbb_last.log")
        try Data("fresh\n".utf8).write(to: b)
        t.check("switches to newer session file",
                waitUntil { sink.lines.last == "fresh" } && tailer.currentFile?.lastPathComponent == b.lastPathComponent,
                "\(sink.lines) \(String(describing: tailer.currentFile?.lastPathComponent))")

        tailer.stop()
        Thread.sleep(forTimeInterval: 0.1)
        let n = sink.lines.count
        try append("after stop\n", to: b)
        Thread.sleep(forTimeInterval: 0.3)
        t.check("stop halts delivery", sink.lines.count == n)

        t.check("newestPlayerLog skips CrashHandler", LogDirectory.newestPlayerLog(in: dir)?.lastPathComponent == b.lastPathComponent)
    }
}
