import CoreGraphics

/// "Craft here" (owner 2026-12-24): the player stands at Jake or the cauldron with a recipe chosen, and
/// Driftline only presses Add Everything, then Craft, again and again. It never walks and never picks a recipe.
public struct CraftHere: Sendable {
    public enum Command: Equatable, Sendable {
        /// `nextRound`: this one is over, wait for the time the user chose.
        /// `askUser`: the game's warning about Add Everything is up. It can't be undone, so only the user answers it.
        case open(CGPoint), addEverything(CGPoint), craft(CGPoint), wait(Int), nextRound, askUser, stop(String)
    }
    private enum Phase { case start, added, crafted(wasComplete: Bool, said: Bool, looks: Int) }

    public private(set) var crafted = 0
    /// What was crafted last, as the game says it.
    public private(set) var lastName: String?
    private var phase = Phase.start
    /// The recipe on screen at the start: Add Everything must never fill another one.
    private var mine: [CraftIngredient]?
    private var blank = 0, strange = 0, opens = 0, unseen = 0
    public init() {}
    public static func waitLeft(every seconds: Int, elapsed: Double) -> Double { max(0, Double(seconds) - elapsed) }

    public mutating func next(_ screen: CraftScreen?) -> Command {
        guard let s = screen, !s.recipe.isEmpty, let open = s.openRecipe else {
            blank += 1
            return blank < 8 ? .wait(500) : .stop("No recipe on screen. Open the menu at Jake or the cauldron, choose a craft, then start again")
        }
        blank = 0
        guard let mine else { mine = s.recipe; return next(s) }
        let kept = s.recipe.filter { i in mine.contains { $0.need == i.need && CraftNames.same($0.name, i.name) } }.count
        guard kept * 2 >= s.recipe.count else {
            strange += 1
            return strange < 3 ? .wait(500) : .stop("Another recipe is on screen")
        }
        strange = 0
        if s.warning { unseen = 0; return .askUser }

        if case .crafted(let wasComplete, let said, let looks) = phase {
            // The game's own words, unless they were already there before Craft; or a full recipe that started over.
            if (s.crafted != nil && !said) || (wasComplete && s.recipe.contains(where: { !$0.done })) {
                crafted += 1
                lastName = s.crafted ?? lastName ?? s.title
                phase = .start
                return .nextRound
            }
            if wasComplete, looks < 3 { phase = .crafted(wasComplete: true, said: said, looks: looks + 1); return .wait(500) }
            phase = .start
            return .nextRound
        }
        guard let w = s.window else {
            // Just after Add Everything the window is still there or changing: look again first.
            if case .added = phase, opens == 0, unseen < 2 { unseen += 1; return .wait(400) }
            opens += 1
            return opens <= 4 ? .open(open) : .stop("Open Recipe doesn't show its window")
        }
        opens = 0
        unseen = 0
        if case .added = phase {
            phase = .crafted(wasComplete: s.unread == 0 && s.recipe.allSatisfy(\.done), said: s.crafted != nil, looks: 0)
            return .craft(w.craft)
        }
        phase = .added
        return .addEverything(w.everything)
    }
}

/// What "Craft here" tells Discord: the first craft at once, then a total at most once a minute, since
/// potions can be crafted every few seconds.
public struct CraftTally: Sendable {
    public static let everySeconds = 60.0
    public private(set) var name = ""
    private var new = 0, total = 0
    private var last = -Double.infinity
    public init() {}
    public mutating func add(_ name: String) { self.name = name; new += 1; total += 1 }
    /// The text to send now, if any. `ending`: the last crafts are told without waiting.
    public mutating func due(at seconds: Double, ending: Bool = false) -> String? {
        guard new > 0, ending || seconds - last >= Self.everySeconds else { return nil }
        defer { new = 0; last = seconds }
        return new == total ? "Crafted \(new)." : "Crafted \(new) more, \(total) since the start."
    }
}
