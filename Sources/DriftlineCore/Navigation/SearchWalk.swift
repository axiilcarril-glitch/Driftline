/// One way back to the fishing spot after a reset (owner's recipe): straight 2 s, turn the camera
/// to one side, then straight while jumping in 1 s legs, checking for the Fish panel after each.
public struct SearchAttempt: Equatable, Codable, Sendable {
    public let turnKey: GameKey
    public let turnMs: Int
    public init(turnKey: GameKey, turnMs: Int) { self.turnKey = turnKey; self.turnMs = turnMs }
}

public enum SearchWalk {
    public static let straightMs = 2000
    public static let legMs = 1000
    public static let attemptMs = 30_000

    /// Distinct attempts: alternate ← / →, sweeping the turn amount so no two are alike.
    public static func attempts(count: Int) -> [SearchAttempt] {
        let amounts = [300, 700, 1100, 1500, 150, 500, 900, 1300, 400, 1000]
        return (0..<count).map { i in
            SearchAttempt(turnKey: i % 2 == 0 ? .right : .left,
                          turnMs: min(1500, amounts[(i / 2) % amounts.count] + (i / 20) * 7))
        }
    }

    /// The same, with the turns that worked lately first, newest first (owner 2026-12-02 18:08: Roblox seems
    /// to respawn at a few spots, each needing its own turn).
    public static func attempts(count: Int, firsts: [SearchAttempt]) -> [SearchAttempt] {
        let plain = attempts(count: count)
        var front: [SearchAttempt] = []
        for f in firsts where !front.contains(f) { front.append(f) }
        return Array((front + plain.filter { !front.contains($0) }).prefix(count))
    }

    /// Adds a turn that just worked to the front of the list, 4 kept at most.
    public static func remember(_ a: SearchAttempt, in hints: [SearchAttempt]) -> [SearchAttempt] {
        Array(([a] + hints.filter { $0 != a }).prefix(4))
    }

    /// The same, with the way that worked last time first (owner 2026-12-02: up to 10 tries of 37 s).
    public static func attempts(count: Int, first: SearchAttempt?) -> [SearchAttempt] {
        let plain = attempts(count: count)
        guard let first, count > 0 else { return plain }
        return Array(([first] + plain.filter { $0 != first }).prefix(count))
    }
}
