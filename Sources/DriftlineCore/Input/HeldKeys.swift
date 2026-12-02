/// Tracks keys currently held down so every exit path can release them.
public struct HeldKeys: Sendable {
    public private(set) var all: Set<GameKey> = []
    public init() {}
    public mutating func pressed(_ k: GameKey) { all.insert(k) }
    public mutating func released(_ k: GameKey) { all.remove(k) }
    public mutating func releaseAll() -> [KeyEventSpec] {
        defer { all.removeAll() }
        return all.sorted { $0.keyCode < $1.keyCode }.map { KeySanitizer.event($0, down: false) }
    }
}

public struct ResetStep: Equatable, Sendable {
    public let key: GameKey
    public let holdMs: Int
    public let gapMs: Int
}

/// Roblox character reset: Esc opens the menu, R is its "Respawn" shortcut. (Enter would open the chat.)
public enum ResetSequence {
    public static let steps: [ResetStep] = [
        ResetStep(key: .escape, holdMs: 60, gapMs: 600),   // the menu takes a moment to open (owner 13:48)
        ResetStep(key: .r, holdMs: 60, gapMs: 250),
    ]
}
