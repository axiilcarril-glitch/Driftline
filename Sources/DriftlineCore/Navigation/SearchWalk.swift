/// One way back to the fishing spot after a reset (owner's recipe): straight 2 s, turn the camera
/// to one side, then straight while jumping in 1 s legs, checking for the Fish panel after each.
public struct SearchAttempt: Equatable, Sendable {
    public let turnKey: GameKey
    public let turnMs: Int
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
}
