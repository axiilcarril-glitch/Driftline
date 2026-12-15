import CoreGraphics

public enum CraftCommand: Equatable, Sendable {
    case press(GameKey)
    case click(CGPoint)
    /// Empty the search bar and type a word.
    case search(CGPoint, String)
    case scroll(CGPoint, lines: Int)
    /// The Craft button: uses up the ingredients, pressed once at most per craft and visit.
    case craft(CGPoint)
    case wait(Int)
    case finished
    case giveUp(String)
}

public struct CraftResult: Equatable, Sendable {
    public var target: CraftTarget
    public var recipe: [CraftIngredient] = []
    public var partial = false
    public var auto = CraftAuto.unknown
    public var craft = CraftOutcome.notTried
    /// Why it couldn't be read.
    public var problem: String?
}

/// One visit in front of Jake: E → Open → for each craft: its tab, search, pick it, read the whole
/// recipe, Craft if allowed and complete, Auto → close. Each answer is checked on the next look.
public struct CraftVisit: Sendable {
    enum Phase: Sendable {
        case opening(presses: Int, since: Int, looks: Int)
        case tab, search
        case pick(looks: Int)
        case picked(looks: Int, clicks: Int)
        case reading(scrolls: Int)
        case window(looks: Int)
        case crafted
        case verify(looks: Int)
        case auto
        case autoPressed(looks: Int)
        case closing(looks: Int)
    }
    private let targets: [CraftTarget]
    private let turnAutoOn: Bool, craftWhenReady: Bool
    private var index = 0
    private var phase = Phase.opening(presses: 0, since: 0, looks: 0)
    private var current: CraftResult
    private var misses = 0
    private var unreadLooks = 0
    public private(set) var results: [CraftResult] = []

    public init(targets: [CraftTarget], turnAutoOn: Bool, craftWhenReady: Bool) {
        self.targets = targets; self.turnAutoOn = turnAutoOn; self.craftWhenReady = craftWhenReady
        current = CraftResult(target: targets.first ?? CraftTarget(name: "", tab: .gear))
    }

    public mutating func next(_ obs: CraftObservation) -> CraftCommand {
        guard !targets.isEmpty else { return .finished }
        guard case .workshop(let s) = obs else { return outside(obs) }
        misses = 0
        switch phase {
        case .opening:
            phase = .tab
            return next(obs)

        case .tab:
            phase = .search
            return s.tabs[current.target.tab].map { .click($0) } ?? .wait(300)

        case .search:
            phase = .pick(looks: 0)
            return s.search.map { .search($0, CraftNames.searchWord(current.target.name)) } ?? .wait(300)

        case .pick(let looks):
            if let p = s.entry(current.target.name) { phase = .picked(looks: 0, clicks: 1); return .click(p) }
            phase = .pick(looks: looks + 1)
            if looks < 4 { return .wait(500) }
            // The search didn't bring it up: empty it and go through the whole list.
            if looks == 4, let bar = s.search { return .search(bar, "") }
            if looks < 30 { return .scroll(CGPoint(x: s.search?.x ?? 0.86, y: 0.6), lines: 4) }
            return fail("Not found in Jake's \(current.target.tab.rawValue) tab: check its name", s)

        case .picked(let looks, let clicks):
            // Only the chosen craft's own recipe is read, never the one shown before.
            if let t = s.title, CraftNames.same(t, current.target.name), !s.recipe.isEmpty {
                phase = .reading(scrolls: 0)
                return .scroll(Self.recipeCentre(s), lines: -10)
            }
            if looks < 4 { phase = .picked(looks: looks + 1, clicks: clicks); return .wait(500) }
            if clicks < 2, let p = s.entry(current.target.name) { phase = .picked(looks: 0, clicks: clicks + 1); return .click(p) }
            return fail("Its recipe didn't show after clicking it", s)

        case .reading(let scrolls):
            if s.unread > 0, unreadLooks < 3 { unreadLooks += 1; return .wait(300) }
            unreadLooks = 0
            if s.unread > 0 { current.partial = true }
            let before = current.recipe.count
            for i in s.recipe {
                if let k = current.recipe.firstIndex(where: { CraftNames.fold($0.name) == CraftNames.fold(i.name) }) { current.recipe[k] = i } else { current.recipe.append(i) }
            }
            // The window shows about 7 lines: scroll until nothing new comes.
            if current.recipe.count > before || scrolls == 0, scrolls < 12 {
                phase = .reading(scrolls: scrolls + 1)
                return .scroll(Self.recipeCentre(s), lines: 3)
            }
            if craftWhenReady, !current.partial, !current.recipe.isEmpty, current.recipe.allSatisfy(\.done), let open = s.openRecipe {
                phase = .window(looks: 0)
                return .click(open)
            }
            phase = .auto
            return next(obs)

        case .window(let looks):
            if let w = s.window { phase = .crafted; return .craft(w.craft) }
            if looks < 6 { phase = .window(looks: looks + 1); return .wait(400) }
            phase = .auto
            return next(obs)

        case .crafted:
            phase = .verify(looks: 0)
            if let w = s.window { return .click(w.close) }
            return .wait(400)

        case .verify(let looks):
            if let w = s.window, looks < 8 { phase = .verify(looks: looks + 1); return .click(w.close) }
            if s.recipe.contains(where: { !$0.done }) { current.craft = .done; phase = .auto; return next(obs) }
            if looks < 8 { phase = .verify(looks: looks + 1); return .wait(400) }
            current.craft = .unconfirmed
            phase = .auto
            return next(obs)

        case .auto:
            guard let on = s.autoOn else { current.auto = .unknown; return finishCraft(s) }
            if on { current.auto = .alreadyOn; return finishCraft(s) }
            // Auto follows one craft: only the first on the list takes it.
            if turnAutoOn, index == 0, let p = s.auto { phase = .autoPressed(looks: 0); return .click(p) }
            current.auto = .off
            return finishCraft(s)

        case .autoPressed(let looks):
            if s.autoOn == true { current.auto = .turnedOn; return finishCraft(s) }
            // Never a second click: it could turn it off again.
            if looks < 1 { phase = .autoPressed(looks: looks + 1); return .wait(500) }
            current.auto = .off
            return finishCraft(s)

        case .closing(let looks):
            if looks >= 5 { return .finished }
            phase = .closing(looks: looks + 1)
            return s.close.map { .click($0) } ?? .wait(400)
        }
    }

    private static func recipeCentre(_ s: CraftScreen) -> CGPoint {
        CGPoint(x: 0.14, y: (s.openRecipe?.y ?? 0.77) - 0.115)
    }

    /// The menu isn't on screen: open it, or it has just been closed.
    private mutating func outside(_ obs: CraftObservation) -> CraftCommand {
        if case .closing = phase { return .finished }
        guard case .opening(let presses, let since, let looks) = phase else {
            misses += 1
            return misses > 10 ? .giveUp("Jake's menu closed while reading it") : .wait(400)
        }
        if looks > 45 { return .giveUp("Jake's menu didn't open") }
        if case .dialog(let open) = obs { phase = .opening(presses: presses, since: 0, looks: looks + 1); return .click(open) }
        // His words come first and the buttons after: E again only if nothing came for 3 s.
        if case .talk = obs, presses == 0 || since >= 6, presses < 4 { phase = .opening(presses: presses + 1, since: 0, looks: looks + 1); return .press(.e) }
        phase = .opening(presses: presses, since: since + 1, looks: looks + 1)
        return .wait(500)
    }

    private mutating func fail(_ why: String, _ s: CraftScreen) -> CraftCommand {
        current.problem = why
        return finishCraft(s)
    }

    private mutating func finishCraft(_ s: CraftScreen) -> CraftCommand {
        results.append(current)
        index += 1
        if index < targets.count {
            current = CraftResult(target: targets[index])
            unreadLooks = 0
            phase = .tab
            return next(.workshop(s))
        }
        phase = .closing(looks: 1)
        return s.close.map { .click($0) } ?? .wait(400)
    }
}
