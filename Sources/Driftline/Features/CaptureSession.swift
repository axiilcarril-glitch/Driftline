import AppKit
import ImageIO
import UniformTypeIdentifiers
import DriftlineCore

/// Records screenshots of the Roblox window so detectors can be built from real frames.
@MainActor
@Observable
final class CaptureSession {
    private(set) var active = false
    private(set) var count = 0
    private(set) var lastError: String?
    private(set) var lastZip: URL?

    @ObservationIgnored private weak var model: AppModel?
    @ObservationIgnored private var folder: URL?
    @ObservationIgnored private var label = ""
    @ObservationIgnored private var timer: Timer?
    @ObservationIgnored private var started = Date()

    init(model: AppModel) { self.model = model }

    static var capturesDirectory: URL { ConfigStore.defaultDirectory.appendingPathComponent("captures", isDirectory: true) }

    func begin(label: String) {
        guard !active else { return }
        let safe = label.isEmpty ? "session" : label.replacingOccurrences(of: "[^A-Za-z0-9-]+", with: "-", options: .regularExpression)
        let stamp = Self.stamp()
        let dir = Self.capturesDirectory.appendingPathComponent("\(stamp)-\(safe)", isDirectory: true)
        do { try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true) }
        catch { lastError = error.localizedDescription; return }
        folder = dir; self.label = safe; count = 0; lastError = nil; started = Date(); active = true
        let interval = max(0.5, model?.config.captureIntervalSeconds ?? 2)
        timer = Timer.scheduledTimer(withTimeInterval: interval, repeats: true) { _ in
            MainActor.assumeIsolated { [weak self] in self?.snapNow(note: "auto") }
        }
        snapNow(note: "start")
    }

    func snapNow(note: String) {
        guard active, let folder else { return }
        count += 1
        let name = String(format: "%04d-%@-%@.png", count, label, note)
        Task {
            do {
                let image = try await ScreenGrabber.grabRobloxWindow()
                try await Task.detached { try Self.writePNG(image, to: folder.appendingPathComponent(name)) }.value
            } catch {
                self.lastError = "\(error)"
            }
        }
    }

    @discardableResult
    func end() async throws -> URL? {
        guard active, let folder else { return nil }
        timer?.invalidate(); timer = nil; active = false
        try? await Task.sleep(for: .milliseconds(500)) // let in-flight grabs finish
        try writeMetadata(to: folder)
        let zip = folder.deletingLastPathComponent().appendingPathComponent(folder.lastPathComponent + ".zip")
        try await Task.detached {
            let p = Process()
            p.executableURL = URL(fileURLWithPath: "/usr/bin/ditto")
            p.arguments = ["-c", "-k", "--keepParent", folder.path, zip.path]
            try p.run(); p.waitUntilExit()
        }.value
        lastZip = zip
        NSWorkspace.shared.activateFileViewerSelecting([zip])
        return zip
    }

    private func writeMetadata(to dir: URL) throws {
        let screen = NSScreen.main
        let frame = RobloxWindow.frame()
        let meta: [String: Any] = [
            "driftlineVersion": DriftlineCore.version,
            "macOS": ProcessInfo.processInfo.operatingSystemVersionString,
            "screenPoints": screen.map { ["w": $0.frame.width, "h": $0.frame.height] } ?? [:],
            "screenScale": screen?.backingScaleFactor ?? 0,
            "robloxWindow": frame.map { ["x": $0.minX, "y": $0.minY, "w": $0.width, "h": $0.height] } ?? [:],
            "label": label,
            "started": ISO8601DateFormatter().string(from: started),
            "ended": ISO8601DateFormatter().string(from: Date()),
            "frames": count,
        ]
        try JSONSerialization.data(withJSONObject: meta, options: [.prettyPrinted, .sortedKeys])
            .write(to: dir.appendingPathComponent("session.json"))
    }

    nonisolated static func writePNG(_ image: CGImage, to url: URL) throws {
        guard let dest = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil) else {
            throw CocoaError(.fileWriteUnknown)
        }
        CGImageDestinationAddImage(dest, image, nil)
        guard CGImageDestinationFinalize(dest) else { throw CocoaError(.fileWriteUnknown) }
    }

    private static func stamp() -> String {
        let f = DateFormatter(); f.dateFormat = "yyyy-MM-dd_HH-mm-ss"; return f.string(from: Date())
    }
}
