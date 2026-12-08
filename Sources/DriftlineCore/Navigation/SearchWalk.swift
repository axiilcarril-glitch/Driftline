/// One way back to the fishing spot after a reset (owner's recipe): straight 2 s, turn the camera
/// to one side, then straight while jumping in 1 s legs, checking for the Fish panel after each.
public struct SearchAttempt: Equatable, Codable, Sendable {
    public let turnKey: GameKey
    public let turnMs: Int
    public init(turnKey: GameKey, turnMs: Int) { self.turnKey = turnKey; self.turnMs = turnMs }
}
