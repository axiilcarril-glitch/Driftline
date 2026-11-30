import Foundation
import DriftlineCore

/// One CSV per minigame: time, line, box and what Driftline did, frame by frame.
/// Used to measure how far a click moves the line and how fast it falls back.
final class ReelTrace: @unchecked Sendable {
    private var handle: FileHandle?
    let fileName: String

    @MainActor init() {
        let stamp = { let f = DateFormatter(); f.dateFormat = "HH-mm-ss"; return f.string(from: Date()) }()
        fileName = "reel-trace-\(stamp).csv"
        let url = RunLog.directory.appendingPathComponent(fileName)
        FileManager.default.createFile(atPath: url.path, contents: Data("t,line,boxStart,boxEnd,barLeft,barRight,inBox,action\n".utf8),
                                       attributes: [.posixPermissions: 0o600])
        handle = try? FileHandle(forWritingTo: url)
        _ = try? handle?.seekToEnd()
    }

    func write(t: Double, reading r: ReelReading?, action: String) {
        let line: String
        if let r {
            line = String(format: "%.3f,%.4f,%.4f,%.4f,%.4f,%.4f,%d,%@\n", t, r.marker, r.zoneStart, r.zoneEnd, r.barLeft, r.barRight, r.markerInZone ? 1 : 0, action)
        } else {
            line = String(format: "%.3f,,,,,,,%@\n", t, action)
        }
        try? handle?.write(contentsOf: Data(line.utf8))
    }

    func close() { try? handle?.close(); handle = nil }
}
