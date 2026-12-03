/// The Roblox chat (owner 2026-12-03): it stays closed, because open it covers Collection's [Exit].
/// Driftline opens it with the chat icon only to check merchants and auras, then closes it.
public enum ChatWindow {
    /// Open when its Here or Server tab is read (the pointer hovering it, so the tabs unfold).
    public static func isOpen(_ boxes: [TextBox]) -> Bool {
        ServerFeed.tab("here", in: boxes) != nil || ServerFeed.tab("server", in: boxes) != nil
    }
}

/// What one chat opening reads: merchants and auras together, never two openings.
public struct ChatCheck: Equatable, Sendable {
    public enum Step: Equatable, Sendable { case merchants, auras }
    public var merchants: Bool
    public var auras: Bool
    public init(merchants: Bool, auras: Bool) { self.merchants = merchants; self.auras = auras }

    public var opensChat: Bool { merchants || auras }
    /// Merchants first: they are read on the Here tab, which the aura look leaves selected afterwards anyway.
    public var steps: [Step] { (merchants ? [Step.merchants] : []) + (auras ? [.auras] : []) }
}
