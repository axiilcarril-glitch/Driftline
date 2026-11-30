import AppKit
import CoreGraphics

@MainActor
enum RobloxWindow {
    static let bundleID = "com.roblox.RobloxPlayer"

    static func runningApp() -> NSRunningApplication? {
        NSWorkspace.shared.runningApplications.first { $0.bundleIdentifier == bundleID && !$0.isTerminated }
    }

    static func isFrontmost() -> Bool {
        NSWorkspace.shared.frontmostApplication?.bundleIdentifier == bundleID
    }

    static func activate() {
        runningApp()?.activate()
    }

    /// Frame (global points) of Roblox's largest on-screen, normal-layer window.
    static func frame() -> CGRect? {
        guard let pid = runningApp()?.processIdentifier,
              let info = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]]
        else { return nil }
        return info
            .filter { ($0[kCGWindowOwnerPID as String] as? pid_t) == pid && ($0[kCGWindowLayer as String] as? Int) == 0 }
            .compactMap { dict -> CGRect? in
                guard let b = dict[kCGWindowBounds as String] as? NSDictionary else { return nil }
                return CGRect(dictionaryRepresentation: b)
            }
            .max { $0.width * $0.height < $1.width * $1.height }
    }
}
