import Foundation

/// The three tabs of Jake's Workshop.
public enum CraftTab: String, Codable, CaseIterable, Sendable { case gear = "Gear", aura = "Aura", item = "Item" }

/// A craft the player wants to follow.
public struct CraftTarget: Codable, Equatable, Hashable, Sendable {
    public var name: String
    public var tab: CraftTab
    public init(name: String, tab: CraftTab) { self.name = name; self.tab = tab }
}

/// One line of a recipe: "Exotic (1/5)".
public struct CraftIngredient: Codable, Equatable, Sendable {
    public var name: String
    public var have: Int
    public var need: Int
    public init(name: String, have: Int, need: Int) { self.name = name; self.have = have; self.need = need }
    public var done: Bool { have >= need }
}

/// What the last check read, to say what came in since.
public struct CraftProgress: Codable, Equatable, Sendable {
    public var name: String
    public var recipe: [CraftIngredient]
    public init(name: String, recipe: [CraftIngredient]) { self.name = name; self.recipe = recipe }
}

/// Crafting at Jake's (owner 2026-12-15): which crafts, how often, and what Driftline may press.
public struct CraftConfig: Codable, Equatable, Sendable {
    public var enabled = false
    /// The first one is the one kept on Auto (the game shows one craft at a time on Auto).
    public var targets: [CraftTarget] = []
    public var everyMinutes = 60
    public var turnAutoOn = true
    /// Uses up the ingredients, so off until the player turns it on.
    public var craftWhenReady = false
    public var route: FlargRoute?
    public var last: [CraftProgress] = []

    public init() {}
    public var active: Bool { enabled && !targets.isEmpty }
    /// The owner's own route first, else the built-in one.
    public func effectiveRoute(builtIn: FlargRoute? = JakeRoute.builtIn) -> FlargRoute? { route ?? builtIn }

    enum CodingKeys: String, CodingKey { case enabled, targets, everyMinutes, turnAutoOn, craftWhenReady, route, last }
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let d = CraftConfig()
        enabled = c.lenient(.enabled, d.enabled)
        targets = c.lenient(.targets, [Lossy<CraftTarget>]()).compactMap(\.value)
        everyMinutes = max(10, c.lenient(.everyMinutes, d.everyMinutes))
        turnAutoOn = c.lenient(.turnAutoOn, d.turnAutoOn)
        craftWhenReady = c.lenient(.craftWhenReady, d.craftWhenReady)
        route = c.lenient(.route, d.route)
        last = c.lenient(.last, [Lossy<CraftProgress>]()).compactMap(\.value)
    }
}

/// The way from the spawn to Jake, the same for everyone (owner 2026-12-15). Before each release, copy
/// the owner's `crafting.route` from config.json here. None recorded yet.
public enum JakeRoute {
    public static let builtIn: FlargRoute? = nil
}

public enum CraftCatalog {
    /// Crafted at Jake's, from bloxodes' gear list of 2026-10-21. New ones can be typed in the app.
    public static let gears = [
        "Aqua Device", "Dark Matter Device", "Darkshader", "Desire Glove", "Eclipse Device", "Exo Gauntlet", "Exoflex Device",
        "Flesh Device", "Frozen Gauntlet", "Galactic Device", "Gemstone Gauntlet", "Genesis Drive", "Gravitational Device",
        "Heavenly Device", "Hologrammer", "Jackpot Gauntlet", "Luck Glove", "Lunar Device", "Neuralyzer", "Pole Light Core Device",
        "Pump Punch", "Ragnaröker", "Shining Star", "Singularity Gauntlet", "Solar Device", "Starshaper", "Subzero Device",
        "The Thing", "Unfathomable Ruins", "Volcanic Device", "Windstorm Device",
    ]
    /// The start of the Aura tab (owner's screenshot 2026-12-16; the list goes on below).
    public static let auras = ["Eclipse", "Hyper-Chromatic", "Atlas · A.T.L.A.S.", "Masterhand", "Matrix · Steampunk"]
    /// The whole Item tab (owner's screenshot 2026-12-16).
    public static let items = ["Strange Controller", "Biome Randomizer", "Item Collector", "Singularity Catalyst"]

    public static func names(_ tab: CraftTab) -> [String] {
        switch tab { case .gear: gears; case .aura: auras; case .item: items }
    }
}

public enum CraftNames {
    /// Letters only, accents dropped, o as a (the game font reads "Grovitotional").
    static func fold(_ s: String) -> String {
        s.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "en_US"))
            .lowercased().replacingOccurrences(of: "o", with: "a").filter { $0.isLetter }
    }
    /// The same name, one misread letter allowed in a long one.
    public static func same(_ a: String, _ b: String) -> Bool {
        let x = fold(a), y = fold(b)
        guard !x.isEmpty, !y.isEmpty else { return false }
        return x == y || (min(x.count, y.count) >= 7 && FishSaleConfig.distance(x, y) <= 1)
    }
    /// What to type in Jake's search bar: the longest run of plain letters (no accents, never Q),
    /// leaving out the words many gears share.
    public static func searchWord(_ name: String) -> String {
        let words = name.lowercased().split { !($0.isASCII && $0.isLetter) || $0 == "q" }.map(String.init)
        let own = words.filter { $0.count >= 2 && !["device", "gauntlet", "glove", "the"].contains($0) }
        return (own.isEmpty ? words : own).reduce("") { $1.count > $0.count ? $1 : $0 }
    }
    /// Ingredients as the game writes them, to undo the font's o/a.
    static let ingredients = [
        "Aquamarine", "Aquatic", "Arcane", "Astral", "Bleeding", "Bounded", "Celestial", "Common", "Copper", "Corrosive", "Crystallized",
        "Diaboli", "Divinus", "Emerald", "Exotic", "Flushed", "Forbidden", "Gear Basing", "Gilded", "Glacier", "Good", "Hazard", "Ink",
        "Jackpot", "Lunar", "Magnetic", "Natural", "Nautilus", "Precious", "Quartz", "Rage", "Rare", "Ruby", "Sapphire", "Sidereum",
        "Solar", "Starlight", "Topaz", "Uncommon", "Undead", "Wind",
    ]
    static func ingredient(_ read: String) -> String {
        ingredients.first { fold($0) == fold(read) } ?? ingredients.first { same($0, read) } ?? read.trimmingCharacters(in: .whitespaces)
    }
}

public enum CraftAuto: Equatable, Sendable { case alreadyOn, turnedOn, off, unknown }
public enum CraftOutcome: Equatable, Sendable { case notTried, done, unconfirmed }

/// The text of the hourly update.
public enum CraftReport {
    public static func text(_ now: [CraftIngredient], before: [CraftIngredient]?, auto: CraftAuto, craft: CraftOutcome = .notTried,
                            partial: Bool = false) -> String {
        func gain(_ i: CraftIngredient) -> Int? { before?.first { CraftNames.same($0.name, i.name) }.map { i.have - $0.have } }
        var lines = ["\(now.filter(\.done).count) of \(now.count) ingredients done"]
        let missing = now.filter { !$0.done }
        if craft == .done { lines.append("**Crafted!** Its recipe has started over.") }
        else if craft == .unconfirmed { lines.append("Pressed Craft, but couldn't confirm it worked: check it at Jake's.") }
        else if missing.isEmpty, !partial { lines.append("Everything is there: ready to craft.") }
        if craft == .notTried, !missing.isEmpty {
            lines.append("Still needed:")
            for i in missing {
                // Fewer than before: it was crafted in between, so there's nothing to compare.
                let change: String = switch gain(i) {
                case 0?: " (no change)"
                case let n? where n > 0: " (+\(n) since the last check)"
                default: ""
                }
                lines.append("• \(i.name) \(i.have)/\(i.need)\(change)")
            }
        }
        let finished = now.filter { $0.done && (gain($0) ?? 0) > 0 }
        if craft == .notTried, !finished.isEmpty {
            lines.append("Just finished: " + finished.map { "\($0.name) (+\(gain($0) ?? 0))" }.joined(separator: ", "))
        }
        if partial { lines.append("Part of the recipe couldn't be read this time.") }
        switch auto {
        case .alreadyOn: break
        case .turnedOn: lines.append("Driftline turned Auto on.")
        case .off: lines.append("Auto is off for this craft.")
        case .unknown: lines.append("Couldn't tell whether Auto is on.")
        }
        return lines.joined(separator: "\n")
    }
}
