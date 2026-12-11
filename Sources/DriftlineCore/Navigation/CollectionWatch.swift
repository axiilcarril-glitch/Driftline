/// Counts Collection failures in a row (owner 2026-12-08: from 09:44 it never opened again, a glitch
/// of that game session). At the 3rd in a row Driftline rejoins the private server, at most once every
/// 30 minutes so it never loops on rejoins.
public struct CollectionWatch: Sendable {
    public static let missesBeforeRejoin = 3
    public static let minSecondsBetweenRejoins = 1800.0
    private var misses = 0
    private var lastRejoin: Double?

    public init() {}

    /// Collection opened: start counting again.
    public mutating func opened() { misses = 0 }

    /// Collection didn't open at time `t` (seconds). True when Driftline should rejoin now.
    public mutating func missed(at t: Double) -> Bool {
        misses += 1
        guard misses >= Self.missesBeforeRejoin else { return false }
        if let last = lastRejoin, t - last < Self.minSecondsBetweenRejoins { return false }
        misses = 0
        lastRejoin = t
        return true
    }
}
