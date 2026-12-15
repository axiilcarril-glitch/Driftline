import CoreGraphics

/// The game's "Daily Rewards" panel (Login Reward, a row of days, a green Claim button, an X at the
/// top right). Owner 2026-12-11: while it is open, the game behind it can't be used. Claim first, then
/// close it. (The "Talk" showing behind it that day was Captain Flarg's: see MerchantVisit.teleported.)
public struct DailyRewards: Equatable, Sendable {
    public let claim: CGPoint?
    public let close: CGPoint?

    /// The X's place from the title's: same row, 0.238 of the window to the right (owner's picture).
    static let closeOffsetX = 0.238
    /// Claim clicks before the X: a Claim that stays (already claimed) is never clicked forever.
    public static let claimTries = 2

    public init(claim: CGPoint?, close: CGPoint?) { self.claim = claim; self.close = close }

    /// What to click after `claims` Claim clicks on this panel.
    public func click(afterClaims claims: Int) -> CGPoint? {
        if claims < Self.claimTries, let claim { return claim }
        return close ?? claim
    }

    public static func read(_ boxes: [TextBox]) -> DailyRewards? {
        func fold(_ s: String) -> String { s.lowercased().replacingOccurrences(of: "o", with: "a").filter { $0.isLetter } }
        let title = boxes.first { fold($0.text) == "dailyrewards" || fold($0.text) == "dailyreward" }
        let login = boxes.contains { fold($0.text).hasPrefix("laginreward") || fold($0.text).hasPrefix("rewardsscalewith") }
        guard title != nil || login else { return nil }
        let claim = boxes.first { b in fold(b.text) == "claim" && (title.map { b.center.y > $0.center.y } ?? true) }?.center
        let x = boxes.first { b in ["x", "×"].contains(b.text.trimmingCharacters(in: .whitespaces).lowercased()) &&
                                   (title.map { abs(b.center.y - $0.center.y) < 0.03 && b.center.x > $0.center.x } ?? false) }?.center
        let close = x ?? title.map { CGPoint(x: min($0.center.x + closeOffsetX, 0.99), y: $0.center.y) }
        guard claim != nil || close != nil else { return nil }
        return DailyRewards(claim: claim, close: close)
    }
}
