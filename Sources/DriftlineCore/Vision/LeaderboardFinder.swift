import CoreGraphics

/// The "MOST ROLLED" leaderboard near the spawn: the landmark that fixes the camera's direction before
/// the route to the fishing spot (owner 2026-12-02 22:55). Found by its title text, not its colours,
/// so a biome's tint or haze doesn't matter.
public enum LeaderboardFinder {
    /// Where the text is read: below the top bar and the player list (whose "Rolls" column must not count).
    public static let region = CGRect(x: 0, y: 0.12, width: 1, height: 0.55)
    /// Where the title is brought on screen: right of the character, who stands in the middle.
    public static let target = 0.7
    /// Tighter than the portal's: a small error in direction grows over a long walk.
    public static let tolerance = 0.02

    static func fold(_ s: String) -> String { s.lowercased().filter(\.isLetter) }

    /// Horizontal centre of the title (0–1 of the window), or nil when it isn't read.
    public static func find(_ boxes: [TextBox]) -> Double? {
        let usable = boxes.filter { $0.rect.minY >= 0.1 }
        // The whole title in one piece ("MOST ROLLED", or misread like "MOST ROLLEO").
        if let b = usable.first(where: { let f = fold($0.text); return f.count <= 12 && f.hasPrefix("mostroll") }) { return b.rect.midX }
        // Or in two pieces on the same line, "MOST" then "ROLLED" to its right.
        for m in usable where fold(m.text) == "most" {
            let line = max(m.rect.height, 0.02) * 2
            if let r = usable.first(where: {
                let f = fold($0.text)
                return f.count <= 7 && f.hasPrefix("roll") && f != "rolls" && $0.rect.minX > m.rect.minX && abs($0.rect.midY - m.rect.midY) < line
            }) { return (m.rect.minX + r.rect.maxX) / 2 }
        }
        return nil
    }
}
