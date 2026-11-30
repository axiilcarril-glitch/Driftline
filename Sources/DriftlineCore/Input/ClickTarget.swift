import CoreGraphics

/// Maps a point normalized to the Roblox window into screen coordinates; never outside the window.
public enum ClickTarget {
    public static let inset: CGFloat = 2

    public static func screenPoint(normalized p: CGPoint, inWindow frame: CGRect) -> CGPoint? {
        guard (0...1).contains(p.x), (0...1).contains(p.y), frame.width > 2 * inset, frame.height > 2 * inset else { return nil }
        let x = min(max(frame.minX + p.x * frame.width, frame.minX + inset), frame.maxX - inset)
        let y = min(max(frame.minY + p.y * frame.height, frame.minY + inset), frame.maxY - inset)
        return CGPoint(x: x, y: y)
    }
}
