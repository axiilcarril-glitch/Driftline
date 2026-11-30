import CoreGraphics
import ScreenCaptureKit

enum ScreenGrabError: Error, CustomStringConvertible {
    case robloxWindowNotFound
    var description: String { "Roblox window not found on screen" }
}

enum ScreenGrabber {
    /// One full-resolution image of the Roblox window only.
    static func grabRobloxWindow() async throws -> CGImage {
        try await grabRobloxWindowWithFrame().0
    }

    /// The image plus the window's frame in screen points.
    static func grabRobloxWindowWithFrame() async throws -> (CGImage, CGRect) {
        let content = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true)
        guard let window = content.windows
            .filter({ $0.owningApplication?.bundleIdentifier == "com.roblox.RobloxPlayer" && $0.windowLayer == 0 })
            .max(by: { $0.frame.width * $0.frame.height < $1.frame.width * $1.frame.height })
        else { throw ScreenGrabError.robloxWindowNotFound }
        let filter = SCContentFilter(desktopIndependentWindow: window)
        let config = SCStreamConfiguration()
        let scale = CGFloat(filter.pointPixelScale)
        config.width = Int(window.frame.width * scale)
        config.height = Int(window.frame.height * scale)
        config.showsCursor = false
        let image = try await SCScreenshotManager.captureImage(contentFilter: filter, configuration: config)
        return (image, window.frame)
    }
}
