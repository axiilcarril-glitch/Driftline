import Foundation

/// The two places to craft: Jake's Workshop, and the cauldron beside Stella (owner 2026-12-16).
public enum CraftStation: String, CaseIterable, Sendable {
    case jake, cauldron
    public var tabs: [CraftTab] { CraftTab.allCases.filter { $0.station == self } }
    public var name: String { self == .jake ? "Jake" : "the potion cauldron" }
    public var menu: String { self == .jake ? "Jake's Workshop" : "Stella's Workshop" }
}

/// The tabs of both menus: Gear, Aura and Item at Jake's, Item (potions) and Lantern at Stella's.
public enum CraftTab: String, Codable, CaseIterable, Sendable {
    case gear = "Gear", aura = "Aura", item = "Item", potion = "Potion", lantern = "Lantern"
    public var station: CraftStation { self == .potion || self == .lantern ? .cauldron : .jake }
    /// What the game writes on the tab.
    public var label: String { self == .potion ? "Item" : rawValue }
}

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
    /// The way to the potion cauldron.
    public var cauldronRoute: FlargRoute?
    public var last: [CraftProgress] = []

    public init() {}
    public var active: Bool { enabled && !targets.isEmpty }
    /// The owner's own route first, else the built-in one.
    public func effectiveRoute(to station: CraftStation) -> FlargRoute? {
        station == .jake ? route ?? JakeRoute.builtIn : cauldronRoute ?? CauldronRoute.builtIn
    }
    public func targets(at station: CraftStation) -> [CraftTarget] { targets.filter { $0.tab.station == station } }
    /// Where there is something to check and a way to get there.
    public var reachable: [CraftStation] { CraftStation.allCases.filter { !targets(at: $0).isEmpty && effectiveRoute(to: $0) != nil } }

    /// Craft here: seconds from one press of Craft to the next, chosen by the user (owner 2026-12-24).
    public var hereEverySeconds = 10
    /// One round takes about 5 s; Roblox disconnects after 20 minutes without input.
    public static func hereSeconds(_ n: Int) -> Int { min(900, max(5, n)) }

    enum CodingKeys: String, CodingKey { case enabled, targets, everyMinutes, turnAutoOn, craftWhenReady, route, cauldronRoute, last, hereEverySeconds }
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let d = CraftConfig()
        enabled = c.lenient(.enabled, d.enabled)
        targets = c.lenient(.targets, [Lossy<CraftTarget>]()).compactMap(\.value)
        everyMinutes = max(10, c.lenient(.everyMinutes, d.everyMinutes))
        turnAutoOn = c.lenient(.turnAutoOn, d.turnAutoOn)
        craftWhenReady = c.lenient(.craftWhenReady, d.craftWhenReady)
        route = c.lenient(.route, d.route)
        cauldronRoute = c.lenient(.cauldronRoute, d.cauldronRoute)
        last = c.lenient(.last, [Lossy<CraftProgress>]()).compactMap(\.value)
        hereEverySeconds = Self.hereSeconds(c.lenient(.hereEverySeconds, d.hereEverySeconds))
    }
}

/// The way from the spawn to Jake, the same for everyone (owner 2026-12-15). Before each release, copy
/// the owner's `crafting.route` from config.json here. Copied 2026-12-25; its test reached Jake.
public enum JakeRoute {
    public static let builtIn: FlargRoute? = FlargRoute(steps: [
        RouteStep(key: .right, down: true, atMs: 198),
        RouteStep(key: .right, down: false, atMs: 1698),
        RouteStep(key: .w, down: true, atMs: 2133),
        RouteStep(key: .space, down: true, atMs: 3154),
        RouteStep(key: .space, down: false, atMs: 3261),
        RouteStep(key: .space, down: true, atMs: 3695),
        RouteStep(key: .space, down: false, atMs: 3838),
        RouteStep(key: .space, down: true, atMs: 4311),
        RouteStep(key: .space, down: false, atMs: 4445),
        RouteStep(key: .space, down: true, atMs: 4869),
        RouteStep(key: .space, down: false, atMs: 5013),
        RouteStep(key: .w, down: false, atMs: 5197),
        RouteStep(key: .space, down: true, atMs: 5547),
        RouteStep(key: .space, down: false, atMs: 5732),
        RouteStep(key: .space, down: true, atMs: 6115),
        RouteStep(key: .space, down: false, atMs: 6344),
        RouteStep(key: .space, down: true, atMs: 6702),
        RouteStep(key: .w, down: true, atMs: 6828),
        RouteStep(key: .w, down: false, atMs: 6954),
        RouteStep(key: .w, down: true, atMs: 7262),
        RouteStep(key: .w, down: false, atMs: 7611),
        RouteStep(key: .w, down: true, atMs: 7830),
        RouteStep(key: .w, down: false, atMs: 8144),
        RouteStep(key: .w, down: true, atMs: 8334),
        RouteStep(key: .w, down: false, atMs: 8666),
        RouteStep(key: .w, down: true, atMs: 8902),
        RouteStep(key: .w, down: false, atMs: 9185),
        RouteStep(key: .d, down: true, atMs: 9359),
        RouteStep(key: .right, down: true, atMs: 10271),
        RouteStep(key: .right, down: false, atMs: 10498),
        RouteStep(key: .w, down: true, atMs: 10927),
        RouteStep(key: .d, down: false, atMs: 10960),
        RouteStep(key: .space, down: false, atMs: 11294),
        RouteStep(key: .a, down: true, atMs: 11981),
        RouteStep(key: .a, down: false, atMs: 13202),
        RouteStep(key: .w, down: false, atMs: 13234),
    ], durationMs: 13242)
}

/// The way from the spawn to the potion cauldron: same rule, from the owner's `crafting.cauldronRoute`.
/// None yet: the owner's recordings haven't reached the cauldron in a test (2026-12-25).
public enum CauldronRoute {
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

    /// Stella's Item tab: seen on the owner's screenshots of 2026-12-16, plus Haste III, Godlike and the two
    /// other Godly versions (not seen there). New ones can be typed in the app.
    public static let potions = ["Fortune Potion I", "Fortune Potion II", "Fortune Potion III", "Haste Potion I", "Haste Potion II",
                                 "Haste Potion III", "Rage Potion", "Diver Potion", "Potion of Bound", "Heavenly Potion",
                                 "Godly Potion (Zeus)", "Godly Potion (Poseidon)", "Godly Potion (Hades)", "Godlike Potion"]
    /// The start of her Lantern tab (the list goes on below).
    public static let lanterns = ["Wind Fairy Lantern", "Frozen Lantern", "Abyssal Lantern", "Gilded Dust Lantern", "Eternal Flaming Lantern"]
    static let all = CraftTab.allCases.flatMap(names)

    public static func names(_ tab: CraftTab) -> [String] {
        switch tab { case .gear: gears; case .aura: auras; case .item: items; case .potion: potions; case .lantern: lanterns }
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
        let (p, i) = split(a), (q, j) = split(b)
        guard i == j else { return false }
        let x = fold(p), y = fold(q)
        guard !x.isEmpty, !y.isEmpty else { return false }
        return x == y || (min(x.count, y.count) >= 7 && FishSaleConfig.distance(x, y) <= 1)
    }
    /// "Fortune Potion II" → ("Fortune Potion", "II"): what tells such potions apart is never guessed.
    /// I is read as l, 1 or |, and II as U.
    static func split(_ s: String) -> (String, String) {
        let words = s.split(separator: " ").map(String.init)
        guard words.count > 1, let last = words.last, last.count <= 3 else { return (s, "") }
        let rest = words.dropLast().joined(separator: " ")
        if last == "L" || last == "XL" { return (rest, last) }
        guard last.allSatisfy({ "Il1|U".contains($0) }) else { return (s, "") }
        return (rest, last.map { $0 == "U" ? "II" : "I" }.joined())
    }
    /// The same numbered potion, badly read ("Fnrtune Dntinn UI" for Fortune Potion III, dark green on black).
    static func looksLike(_ read: String, _ name: String) -> Bool {
        let (p, i) = split(read), (q, j) = split(name)
        let x = Array(fold(p)), y = Array(fold(q))
        return !i.isEmpty && i == j && x.count == y.count && x.count >= 9 && zip(x, y).filter { $0 != $1 }.count <= x.count / 3
    }
    /// What to type in Jake's search bar: the longest run of plain letters (no accents, never Q),
    /// leaving out the words many gears share.
    public static func searchWord(_ name: String) -> String {
        let words = PotionCatalog.tileName(name).lowercased().split { !($0.isASCII && $0.isLetter) || $0 == "q" }.map(String.init)
        let own = words.filter { $0.count >= 2 && !["device", "gauntlet", "glove", "the", "potion", "lantern"].contains($0) }
        return (own.isEmpty ? words : own).reduce("") { $1.count > $0.count ? $1 : $0 }
    }
    /// Ingredients as the game writes them, to undo the font's o/a.
    static let ingredients = [
        "Aquamarine", "Aquatic", "Arcane", "Astral", "Bleeding", "Bounded", "Celestial", "Common", "Copper", "Corrosive", "Crystallized",
        "Diaboli", "Divinus", "Emerald", "Exotic", "Flushed", "Forbidden", "Gear Basing", "Gilded", "Glacier", "Good", "Hazard", "Ink",
        "Jackpot", "Lunar", "Magnetic", "Natural", "Nautilus", "Powered", "Precious", "Quartz", "Rage", "Rare", "Ruby", "Sapphire", "Sidereum",
        "Solar", "Starlight", "Topaz", "Uncommon", "Undead", "Wind",
        "Lucky Potion", "Lucky Potion L", "Lucky Potion XL", "Speed Potion", "Speed Potion L", "Speed Potion XL",
    ] + CraftCatalog.potions
    static func ingredient(_ read: String) -> String {
        ingredients.first { fold($0) == fold(read) && split($0).1 == split(read).1 } ?? ingredients.first { same($0, read) }
            // "Ouartz": short, so one wrong letter only from six up.
            ?? ingredients.first { let a = fold($0), b = fold(read); return a.count == 6 && b.count == 6 && FishSaleConfig.distance(a, b) <= 1 } ?? read.trimmingCharacters(in: .whitespaces)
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
        else if craft == .unconfirmed { lines.append("Pressed Craft, but couldn't confirm it worked: check it in the game.") }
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
