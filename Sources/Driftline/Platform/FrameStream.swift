import CoreGraphics
import CoreMedia
import CoreVideo
import ScreenCaptureKit
import DriftlineCore

/// A continuous video stream of one region of the Roblox window (up to 60 fps), for the minigame.
/// Much faster than taking one screenshot per frame.
final class FrameStream: NSObject, SCStreamOutput, @unchecked Sendable {
    private var stream: SCStream?
    private let queue = DispatchQueue(label: "driftline.framestream")
    private let lock = NSLock()
    private var latest: RGBAImage?
    private var seq = 0

    /// - Parameter region: part of the window to capture, normalized to the window (0–1).
    func start(region: CGRect) async throws {
        let content = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true)
        guard let window = content.windows
            .filter({ $0.owningApplication?.bundleIdentifier == "com.roblox.RobloxPlayer" && $0.windowLayer == 0 })
            .max(by: { $0.frame.width * $0.frame.height < $1.frame.width * $1.frame.height })
        else { throw ScreenGrabError.robloxWindowNotFound }
        let filter = SCContentFilter(desktopIndependentWindow: window)
        let scale = CGFloat(filter.pointPixelScale)
        let src = CGRect(x: region.minX * window.frame.width, y: region.minY * window.frame.height,
                         width: region.width * window.frame.width, height: region.height * window.frame.height)
        let cfg = SCStreamConfiguration()
        cfg.sourceRect = src
        // Full resolution: at half resolution the line marker and box edges became too noisy (measured).
        cfg.width = Int(src.width * scale)
        cfg.height = Int(src.height * scale)
        cfg.pixelFormat = kCVPixelFormatType_32BGRA
        cfg.minimumFrameInterval = CMTime(value: 1, timescale: 60)
        cfg.queueDepth = 3
        cfg.showsCursor = false
        let s = SCStream(filter: filter, configuration: cfg, delegate: nil)
        try s.addStreamOutput(self, type: .screen, sampleHandlerQueue: queue)
        try await s.startCapture()
        stream = s
    }

    func stop() async {
        try? await stream?.stopCapture()
        stream = nil
        lock.withLock { latest = nil }
    }

    func stream(_ stream: SCStream, didOutputSampleBuffer sb: CMSampleBuffer, of type: SCStreamOutputType) {
        guard type == .screen, let pb = sb.imageBuffer else { return }
        CVPixelBufferLockBaseAddress(pb, .readOnly)
        defer { CVPixelBufferUnlockBaseAddress(pb, .readOnly) }
        guard let base = CVPixelBufferGetBaseAddress(pb) else { return }
        let w = CVPixelBufferGetWidth(pb), h = CVPixelBufferGetHeight(pb), bpr = CVPixelBufferGetBytesPerRow(pb)
        let bytes = [UInt8](UnsafeBufferPointer(start: base.assumingMemoryBound(to: UInt8.self), count: bpr * h))
        let img = RGBAImage(bgra: bytes, width: w, height: h, bytesPerRow: bpr)
        lock.withLock { latest = img; seq += 1 }
    }

    /// The next frame newer than `after` (waits up to `timeout`); returns it and its sequence number.
    func next(after: Int, timeout: Double = 0.25) async -> (RGBAImage, Int)? {
        let end = Date().addingTimeInterval(timeout)
        while Date() < end {
            if let f = lock.withLock({ seq > after ? latest.map { ($0, seq) } : nil }) { return f }
            try? await Task.sleep(for: .milliseconds(3))
        }
        return nil
    }
}
