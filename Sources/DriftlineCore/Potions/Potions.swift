import Foundation

/// Every potion name, as the game writes it (bloxodes list read 2026-12-01, plus the owner's Miracle rose).
/// Godlike Potion and the three Godly Potions are different potions (owner, 2026-12-01; wiki names).
/// The Godly versions all show as "Godly Potion" on their tile (owner's screenshot): their description tells
/// them apart ([Lord of the Sky] Zeus, [Lord of the Sea] Poseidon, [Lord of the Hell] Hades).
public enum PotionCatalog {
    public static let owners = ["Oblivion Potion", "Heavenly Potion", "Godlike Potion",
                                "Godly Potion (Zeus)", "Godly Potion (Poseidon)", "Godly Potion (Hades)",
                                "Potion of Bound", "Miracle Rose", "Warp Potion", "Transcendent Potion"]

    /// Words the selected item's description must contain, for potions that share a tile name.
    static let versionText = ["Godly Potion (Zeus)": "lordofthesky", "Godly Potion (Poseidon)": "lordofthesea",
                              "Godly Potion (Hades)": "lordofthehell"]

    /// The name written on the tile: "Godly Potion (Zeus)" → "Godly Potion".
    public static func tileName(_ name: String) -> String {
        guard let i = name.firstIndex(of: "(") else { return name }
        return name[..<i].trimmingCharacters(in: .whitespaces)
    }

    /// Which Godly version a description names ("Lord of the Sea" → Poseidon), if any.
    public static func version(of description: String) -> String? {
        let f = description.lowercased().filter { $0.isLetter }
        return versionText.first { f.contains($0.value) }?.key
    }

    /// Whether the selected item's description is this potion's version (always true without versions).
    public static func isVersion(_ name: String, description: String) -> Bool {
        guard let key = versionText[name] else { return true }
        return description.lowercased().filter { $0.isLetter }.contains(key)
    }

    /// Words an item's own description contains (and must not), to recognise it when it was already
    /// selected (owner 23:27). Both texts read in game: the Controller's "A Dimension-Manipulating device, that
    /// seems somewhat unstable.", the Randomizer's "A Fully Functional Dimension-Manipulating device." (owner 2026-12-08).
    static let signatures: [String: (has: String, not: String)] = [
        "Strange Controller": ("dimensionmanipulating", "fullyfunctional"),
        "Biome Randomizer": ("fullyfunctionaldimensionmanipulating", "unstable"),
    ]

    /// A strong signature is a phrase no other item has: enough on its own, even if the text didn't change
    /// since the click. Both biome items have one.
    public static func isStrongSignature(_ name: String) -> Bool { signatures[name] != nil }

    /// Whether the selected item's description is this item's own (false for names without one).
    public static func isSignature(_ name: String, description: String) -> Bool {
        guard let sig = signatures[name] else { return false }
        let f = description.lowercased().filter { $0.isLetter }
        return f.contains(sig.has) && !f.contains(sig.not)
    }

    public static let others = [
        "Popping Potion", "Potion of the Dune", "Red Moon Potion I", "Red Moon Potion II",
        "Tutorial Potion", "Tear of the Goddess", "Void Heart", "Tidal Shifter Potion",
        "Huge Fortune Potion I", "Fortune Spoid I", "Fortune Spoid II", "Fortune Spoid III", "Gladiator Potion",
        "Lucky Potion", "Lucky Potion L", "Lucky Potion XL", "Mixed Potion", "Sizemax Potion", "Sizemin Potion",
        "Speed Potion", "Speed Potion L", "Speed Potion XL", "Strange Potion I", "Strange Potion II",
        "Universe Potion I", "Raid Potion", "Forbidden Potion I", "Forbidden Potion II", "Forbidden Potion III",
        "Fortune Potion I", "Fortune Potion II", "Fortune Potion III", "Haste Potion I", "Haste Potion II",
        "Haste Potion III", "Jewelry Potion", "Zombie Potion", "Diver Potion", "Rage Potion",
    ]

    public static let all = owners + others + BiomeItemCatalog.items

    /// Every potion once, alphabetical: the Potions tab's single list (owner 2026-12-03).
    /// "Heavenly Potion I" was the same potion as "Heavenly Potion" and is gone.
    public static let potions = (owners + others).sorted { $0.localizedCaseInsensitiveCompare($1) == .orderedAscending }
    /// The Potions tab's groups (owner 2026-12-03: one long list is hard to read). Each potion in one group,
    /// alphabetical inside it; anything not placed below lands in Special.
    public static var groups: [(title: String, names: [String])] {
        let big: Set<String> = ["Oblivion Potion", "Heavenly Potion", "Godlike Potion", "Godly Potion (Zeus)",
                                "Godly Potion (Poseidon)", "Godly Potion (Hades)", "Potion of Bound", "Miracle Rose",
                                "Warp Potion", "Transcendent Potion", "Universe Potion I", "Huge Fortune Potion I",
                                "Forbidden Potion I", "Forbidden Potion II", "Forbidden Potion III"]
        let small: Set<String> = ["Lucky Potion", "Lucky Potion L", "Lucky Potion XL", "Fortune Potion I",
                                  "Fortune Potion II", "Fortune Potion III", "Fortune Spoid I", "Fortune Spoid II",
                                  "Fortune Spoid III", "Mixed Potion", "Strange Potion I", "Strange Potion II",
                                  "Tutorial Potion"]
        let speed: Set<String> = ["Speed Potion", "Speed Potion L", "Speed Potion XL",
                                  "Haste Potion I", "Haste Potion II", "Haste Potion III"]
        return [("Big luck", potions.filter(big.contains)),
                ("Small luck", potions.filter(small.contains)),
                ("Speed", potions.filter(speed.contains)),
                ("Special", potions.filter { !big.contains($0) && !small.contains($0) && !speed.contains($0) })]
    }
    /// Old names kept in saved settings → their name now.
    static let renamed = ["Heavenly Potion I": "Heavenly Potion"]

    /// What to type in the inventory search: the longest word that isn't "potion" or a roman numeral
    /// (one word: no space, so a missed click on the search bar can't make the character jump).
    public static func searchWord(_ name: String) -> String {
        let skip: Set<String> = ["potion", "of", "the", "i", "ii", "iii", "l", "xl"]
        let words = tileName(name).lowercased().split(separator: " ").map(String.init).filter { !skip.contains($0) }
        return words.max { $0.count < $1.count }?.filter { $0.isLetter } ?? name.lowercased().filter { $0.isLetter }
    }

    /// Letters only, the game font's o/a folded (OCR reads "a" as "o").
    public static func fold(_ s: String) -> String { s.lowercased().replacingOccurrences(of: "o", with: "a").filter { $0.isLetter } }

    /// The catalog name for a name read on a tile, if it is one.
    public static func canonical(_ read: String) -> String? {
        let f = fold(read)
        return all.first { fold($0) == f }
    }
}

/// Potions popped when a chosen biome arrives (owner, 2026-12-01).
public struct PotionConfig: Codable, Equatable, Sendable {
    /// "Max": pop until the potion no longer shows in the inventory.
    public static let max = 999
    public static let ownersBiomes: Set<String> = ["Glitched", "Dreamspace", "Radiant Forest", "Cyberspace"]
    public static let allBiomes = ["Glitched", "Dreamspace", "Radiant Forest", "Cyberspace", "Starfall", "Null",
                                   "Corruption", "Hell", "Heaven", "Sandstorm", "Rainy", "Snowy", "Windy"]

    public var enabled = false
    public var biomes: Set<String> = Self.ownersBiomes
    /// Potion name → pops per biome (1…, or `max`). Absent or 0: not used.
    public var pops: [String: Int] = [:]
    /// Each potion's description as read once confirmed: lets Driftline recognise it when it is already
    /// selected (kept between runs).
    public var descriptions: [String: String] = [:]
    /// Biome item → minutes between uses. Absent or 0: not used.
    public var itemMinutes: [String: Int] = [:]

    public init() {}

    enum CodingKeys: String, CodingKey { case enabled, biomes, pops, descriptions, itemMinutes }
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let d = PotionConfig()
        enabled = c.lenient(.enabled, d.enabled)
        biomes = c.lenient(.biomes, d.biomes)
        pops = c.lenient(.pops, d.pops)
        for (old, new) in PotionCatalog.renamed {
            if let n = pops.removeValue(forKey: old) { pops[new] = Swift.max(n, pops[new] ?? 0) }
        }
        descriptions = c.lenient(.descriptions, d.descriptions)
        itemMinutes = c.lenient(.itemMinutes, d.itemMinutes)
    }

    /// Potions to pop, in catalog order.
    public var plan: [(String, Int)] {
        PotionCatalog.all.compactMap { n in pops[n].flatMap { $0 > 0 ? (n, $0) : nil } }
    }

    func triggers(_ biome: String?) -> Bool {
        guard let biome else { return false }
        let f = PotionCatalog.fold(biome)
        return biomes.contains { PotionCatalog.fold($0) == f }
    }
}

/// Decides when to pop: once each time a chosen biome starts.
public struct PotionTrigger: Sendable {
    private var poppedFor: String?
    public init() {}

    public mutating func shouldPop(biome: String?, config: PotionConfig) -> Bool {
        guard config.enabled, !config.plan.isEmpty, config.triggers(biome), let biome else { poppedFor = nil; return false }
        if poppedFor == biome { return false }
        poppedFor = biome
        return true
    }

    public func isActive(biome: String?, config: PotionConfig) -> Bool { config.triggers(biome) }
}

/// Items that change the biome (owner, 2026-12-01), used like the potions: search, select, Use.
/// Cooldowns per player from the Sol's RNG wiki (Strange Controller 20 min, Biome Randomizer 35 min).
public enum BiomeItemCatalog {
    public static let items = ["Strange Controller", "Biome Randomizer"]
    public static let cooldownMinutes = ["Strange Controller": 20, "Biome Randomizer": 35]
}

/// When to use the biome items: every X minutes (never under the game's cooldown), and only while none
/// of the chosen biomes is on (owner, 2026-12-01).
public struct BiomeItemTimer: Sendable {
    private var lastUsed: [String: Int] = [:]
    public init() {}

    public func due(nowS: Int, biome: String?, config: PotionConfig) -> [String] {
        guard !config.triggers(biome) else { return [] }
        return BiomeItemCatalog.items.filter { name in
            guard let m = config.itemMinutes[name], m > 0 else { return false }
            let every = max(m, BiomeItemCatalog.cooldownMinutes[name] ?? 0) * 60
            return lastUsed[name].map { nowS - $0 >= every } ?? true
        }
    }

    public mutating func used(_ names: [String], nowS: Int) {
        for n in names { lastUsed[n] = nowS }
    }
}
